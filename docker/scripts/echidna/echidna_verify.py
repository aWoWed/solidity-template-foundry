#!/usr/bin/env python3
"""Runs each Echidna proof and its canary on its own and checks the verdicts."""

import argparse
import asyncio
import json
import os
import re
import signal
import subprocess
import sys
import time
from contextlib import suppress
from pathlib import Path
from tempfile import TemporaryDirectory, mkdtemp

SCRIPT = Path("docker/scripts/echidna/echidna_verify.py")
CONFIG = Path("echidna.yaml")
HARNESS = Path("test/recon")

PROOF_PREFIX = "prove_"
CANARY_PREFIX = "check_reach_"

SMALL_RUN_PROOFS = 5
SMALL_PROOF_SECONDS, SMALL_RUN_SECONDS = 30, 180
BIG_PROOF_SECONDS, BIG_RUN_SECONDS = 60, 300
LOADING_SECONDS = 20
PARALLEL = 3

ROW = "{:<18} {:<40} {:<9} {:>3} s  {}"


def check_version() -> None:
    if not SCRIPT.exists():
        sys.exit("run it from the repo root")
    if SCRIPT.read_bytes() != Path(__file__).read_bytes():
        sys.exit(f"{SCRIPT} has changed, rebuild the container")


def find_files(contracts: list[str]) -> list[Path]:
    files = sorted(HARNESS.rglob("*.sol"))
    if not contracts:
        contracts = [file.stem for file in files if file.match("Crytic*Proofs.sol")]
    if not contracts:
        sys.exit(f"no Crytic*Proofs contract in {HARNESS}")
    found: list[Path] = []
    for contract in contracts:
        matches = [file for file in files if file.stem == contract]
        if not matches:
            sys.exit(f"no {contract}.sol in {HARNESS}")
        if len(matches) > 1 or matches[0] in found:
            sys.exit(f"{contract} appears twice")
        found.append(matches[0])
    return found


def build(files: list[Path], tmp: str) -> None:
    env = dict(
        os.environ,
        FOUNDRY_OUT=f"{tmp}/out",
        FOUNDRY_CACHE_PATH=f"{tmp}/cache",
        FOUNDRY_DYNAMIC_TEST_LINKING="false",
    )
    forge = [
        "forge", "build", "--deny", "never",
        "--build-info", "--build-info-path", f"{tmp}/out/build-info",
        *map(str, files),
    ]
    export = [
        "crytic-compile", ".", "--foundry-ignore-compile", "--foundry-out-directory", f"{tmp}/out",
        "--export-zip", f"{tmp}/build.zip", "--export-dir", f"{tmp}/export",
    ]
    for command in (forge, export):
        result = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if result.returncode != 0:
            sys.exit(result.stdout)


def get_name(function: str) -> str:
    return function.split("(")[0]


def get_functions(file: Path, tmp: str) -> list[str]:
    contract = file.stem
    artifact = Path(tmp, "out", file.name, f"{contract}.json")
    if not artifact.exists():
        sys.exit(f"no contract {contract} in {file}")
    methods = json.loads(artifact.read_text())["methodIdentifiers"]
    functions = sorted(method for method in methods if method.startswith((PROOF_PREFIX, CANARY_PREFIX)))

    names = [get_name(function) for function in functions]
    for name in names:
        if names.count(name) > 1:
            sys.exit(f"{contract} has {name} twice")
    proofs = [function for function in functions if function.startswith(PROOF_PREFIX)]
    if not proofs:
        sys.exit(f"no proofs in {contract}")
    for proof in proofs:
        canary = proof.replace(PROOF_PREFIX, CANARY_PREFIX, 1)
        if canary not in functions:
            sys.exit(f"{contract} has no {canary}")
    return functions


def get_limits(proofs: int) -> tuple[int, int]:
    if proofs <= SMALL_RUN_PROOFS:
        seconds, run_seconds = SMALL_PROOF_SECONDS, SMALL_RUN_SECONDS
    else:
        seconds, run_seconds = BIG_PROOF_SECONDS, BIG_RUN_SECONDS
    asked = os.environ.get("PROOF_SECONDS")
    if asked:
        if not asked.isdecimal() or not 1 <= int(asked) <= seconds:
            sys.exit(f"PROOF_SECONDS has to be from 1 to {seconds}")
        seconds = int(asked)
    return seconds, run_seconds


def read_verdict(function: str, log: str) -> str:
    log = re.sub(r"\x1b\[[0-9;]*m", "", log)
    lines = re.findall(rf"^{re.escape(function)}:(.*)", log, re.M)
    if len(lines) != 1:
        return "none"
    match = re.match(r" *(verified|failed!|passed!|passing)", lines[0])
    if not match:
        return "none"
    verdict = match[1]
    if function.startswith(CANARY_PREFIX) and verdict == "failed!" and "Log(«reach»)" not in log:
        return "elsewhere"
    return verdict


async def run_echidna(contract: str, function: str, seconds: int, deadline: float, tmp: str) -> tuple[str, str]:
    start = time.monotonic()
    limit = min(seconds + LOADING_SECONDS, deadline - start)
    if limit < 1:
        return "none", "-"

    command = [
        "echidna", f"{tmp}/build.zip", "--contract", contract, "--config", str(CONFIG.resolve()),
        "--test-mode", "verification", "--disable-slither", "--format", "text",
        "--timeout", str(seconds), "--sym-exec-timeout", str(seconds), "--sym-exec-target", get_name(function),
    ]
    folder = mkdtemp(dir=tmp)
    log = Path(folder, "log")
    with log.open("wb") as out:
        process = await asyncio.create_subprocess_exec(
            *command, cwd=folder, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT, process_group=0
        )
    try:
        with suppress(TimeoutError):
            await asyncio.wait_for(process.wait(), limit)
    finally:
        # the whole group, because a solver can outlive echidna
        with suppress(ProcessLookupError):
            os.killpg(process.pid, signal.SIGKILL)
        await process.wait()

    end = time.monotonic()
    if end >= deadline:
        return "none", "-"
    return read_verdict(function, log.read_bytes().decode(errors="replace")), str(int(end - start))


async def run_all(jobs: list[tuple[str, str]], seconds: int, deadline: float, tmp: str) -> bool:
    slots = asyncio.Semaphore(PARALLEL)

    async def run(contract: str, function: str) -> tuple[str, str]:
        async with slots:
            return await run_echidna(contract, function, seconds, deadline, tmp)

    trusted = True
    async with asyncio.TaskGroup() as group:
        tasks = [group.create_task(run(*job)) for job in jobs]
        for (contract, function), task in zip(jobs, tasks, strict=True):
            verdict, took = await task
            expected = "verified" if function.startswith(PROOF_PREFIX) else "failed!"
            note = "ok"
            if verdict != expected:
                trusted = False
                note = f"NOT TRUSTED, expected {expected}"
            print(ROW.format(contract, get_name(function), verdict, took, note), flush=True)
    return trusted


def main() -> None:
    start = time.monotonic()
    parser = argparse.ArgumentParser(prog="echidna-verify", description=__doc__)
    parser.add_argument("contracts", nargs="*", help="every Crytic*Proofs contract by default")
    args = parser.parse_args()
    check_version()
    files = find_files(args.contracts)

    with TemporaryDirectory() as tmp:
        build(files, tmp)
        build_time = time.monotonic() - start
        jobs = [(file.stem, function) for file in files for function in get_functions(file, tmp)]
        proofs = sum(function.startswith(PROOF_PREFIX) for _, function in jobs)
        seconds, run_seconds = get_limits(proofs)
        if build_time >= run_seconds:
            sys.exit(f"the build took the whole limit of {run_seconds} s")
        trusted = asyncio.run(run_all(jobs, seconds, start + run_seconds, tmp))

    total = time.monotonic() - start
    print(f"{proofs} proofs, {seconds} s each, build {build_time:.0f} s, total {total:.0f} s of {run_seconds} s")
    if not trusted:
        sys.exit(1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("stopped")
