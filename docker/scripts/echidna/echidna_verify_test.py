"""Tests echidna_verify.py without Echidna. Run them with npm run test:verify."""

import asyncio
import io
import json
import os
import stat
import subprocess
import time
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import mock

import echidna_verify as verify

PROOF = "prove_sum(uint8)"
CANARY = "check_reach_sum(uint8)"
VERIFIED = f"echo '{PROOF}: verified'"
HANG = "sleep 10"
A_LOT = 1000


class VerdictTest(unittest.TestCase):
    def test_proof(self):
        for log, verdict in [
            ("prove_sum(uint8): verified", "verified"),
            ("prove_sum(uint8): failed!", "failed!"),
            ("prove_sum(uint8): passed!", "passed!"),
            ("prove_sum(uint8): passing", "passing"),
            ("\x1b[1;32mprove_sum(uint8): \x1b[0mverified", "verified"),
            ("", "none"),
            ("prove_sumOfAll(uint8): verified", "none"),
            ("prove_sum(int16): verified", "none"),
            ("prove_sum(uint8): not verified", "none"),
            ("prove_sum(uint8):\nprove_sum(uint8): verified", "none"),
            ("prove_sum(uint8): verified\nprove_sum(uint8): failed!", "none"),
            ("noise prove_sum(uint8): verified", "none"),
            ("noise\rprove_sum(uint8): verified", "none"),
        ]:
            with self.subTest(log):
                self.assertEqual(verify.read_verdict(PROOF, log), verdict)

    def test_canary(self):
        failed = f"{CANARY}: failed!\n"
        self.assertEqual(verify.read_verdict(CANARY, failed + "emit Log(«reach»)"), "failed!")
        self.assertEqual(verify.read_verdict(CANARY, failed + "emit Log(«balance»)"), "elsewhere")
        self.assertEqual(verify.read_verdict(CANARY, f"{CANARY}: verified"), "verified")

    def test_other_signatures(self):
        self.assertEqual(verify.read_verdict("prove_verified()", "prove_verified(): passing"), "passing")
        pair = "prove_pair((uint128,bool),uint8)"
        self.assertEqual(verify.read_verdict(pair, f"{pair}: verified"), "verified")


class VersionTest(unittest.TestCase):
    def test_check_version(self):
        script = Path(self.enterContext(TemporaryDirectory()), "echidna_verify.py")
        self.enterContext(mock.patch.object(verify, "SCRIPT", script))
        with self.assertRaisesRegex(SystemExit, "repo root"):
            verify.check_version()
        script.write_bytes(Path(verify.__file__).read_bytes())
        verify.check_version()
        script.write_text("edited")
        with self.assertRaisesRegex(SystemExit, "rebuild"):
            verify.check_version()


class ContractTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(self.enterContext(TemporaryDirectory()))
        self.enterContext(mock.patch.object(verify, "HARNESS", self.tmp))

    def add_files(self, *files):
        for file in files:
            path = self.tmp / file
            path.parent.mkdir(exist_ok=True)
            path.touch()

    def find(self, *contracts):
        return [file.stem for file in verify.find_files(contracts)]

    def functions(self, *functions):
        artifact = self.tmp / "out/CryticProofs.sol/CryticProofs.json"
        artifact.parent.mkdir(parents=True, exist_ok=True)
        artifact.write_text(json.dumps({"methodIdentifiers": dict.fromkeys(functions)}))
        return verify.get_functions(Path("CryticProofs.sol"), self.tmp)

    def test_find_files(self):
        self.add_files("CryticProofs.sol", "CryticTester.sol", "Token/CryticTokenProofs.sol")
        self.assertEqual(self.find(), ["CryticProofs", "CryticTokenProofs"])
        self.assertEqual(self.find("CryticTokenProofs"), ["CryticTokenProofs"])
        for contracts in (["Missing"], ["Crytic*"], ["CryticProofs", "CryticProofs"]):
            with self.subTest(contracts), self.assertRaises(SystemExit):
                self.find(*contracts)

    def test_two_files_with_one_name(self):
        self.add_files("CryticProofs.sol", "Token/CryticProofs.sol")
        for contracts in ([], ["CryticProofs"]):
            with self.subTest(contracts), self.assertRaisesRegex(SystemExit, "twice"):
                self.find(*contracts)

    def test_get_functions(self):
        self.assertEqual(self.functions("setup()", PROOF, CANARY), [CANARY, PROOF])
        for functions, error in [
            ((), "no proofs"),
            ((CANARY, "proveSum(uint8)"), "no proofs"),
            ((PROOF,), "has no check_reach_sum"),
            ((PROOF, "check_reach_sum(uint16)"), "has no check_reach_sum"),
            ((PROOF, "prove_sum(uint16)", CANARY), "has prove_sum twice"),
        ]:
            with self.subTest(functions), self.assertRaisesRegex(SystemExit, error):
                self.functions(*functions)


class LimitTest(unittest.TestCase):
    def limits(self, proofs, asked=""):
        with mock.patch.dict(os.environ, PROOF_SECONDS=asked):
            return verify.get_limits(proofs)

    def test_limits(self):
        small = verify.SMALL_PROOF_SECONDS, verify.SMALL_RUN_SECONDS
        big = verify.BIG_PROOF_SECONDS, verify.BIG_RUN_SECONDS
        self.assertEqual(self.limits(verify.SMALL_RUN_PROOFS), small)
        self.assertEqual(self.limits(verify.SMALL_RUN_PROOFS + 1), big)

    def test_proof_seconds(self):
        highest = verify.SMALL_PROOF_SECONDS
        self.assertEqual(self.limits(1, str(highest)), (highest, verify.SMALL_RUN_SECONDS))
        self.assertEqual(self.limits(1, "2"), (2, verify.SMALL_RUN_SECONDS))
        for asked in (str(highest + 1), "0", "-1", "1.5", "abc", "²"):
            with self.subTest(asked), self.assertRaisesRegex(SystemExit, f"from 1 to {highest}"):
                self.limits(1, asked)


class RunTest(unittest.TestCase):
    def tearDown(self):
        left = subprocess.run(["pgrep", "-fx", HANG], stdout=subprocess.PIPE, text=True).stdout
        self.assertEqual(left, "", "a process is still running")

    def run_fake(self, script, seconds=1, left=A_LOT, stop_after=None):
        with TemporaryDirectory() as tmp:
            args = Path(tmp, "args")
            echidna = Path(tmp, "echidna")
            echidna.write_text(f'#!/usr/bin/env bash\necho "$@" > {args}\n{script}\n')
            echidna.chmod(stat.S_IRWXU)
            with (
                mock.patch.dict(os.environ, PATH=f"{tmp}:{os.environ['PATH']}"),
                mock.patch.object(verify, "LOADING_SECONDS", 0),
            ):
                run = verify.run_echidna("CryticProofs", PROOF, seconds, time.monotonic() + left, tmp)
                result = asyncio.run(asyncio.wait_for(run, stop_after))
            return result, args.read_text() if args.exists() else None

    def test_verdict(self):
        result, args = self.run_fake(VERIFIED)
        self.assertEqual(result, ("verified", "0"))
        self.assertIn("--contract CryticProofs", args)
        self.assertIn("--timeout 1 --sym-exec-timeout 1 --sym-exec-target prove_sum", args)

    def test_crash(self):
        result, _ = self.run_fake("exit 1")
        self.assertEqual(result, ("none", "0"))

    def test_hanging(self):
        for script in (f"exec {HANG}", f"{HANG} & wait"):
            with self.subTest(script):
                result, _ = self.run_fake(script)
                self.assertEqual(result, ("none", "1"))

    def test_solver_left_running(self):
        result, _ = self.run_fake(f"{HANG} & {VERIFIED}")
        self.assertEqual(result, ("verified", "0"))

    def test_stopped_by_the_user(self):
        # Ctrl-C cancels a run the same way, tearDown looks for leftovers
        with self.assertRaises(TimeoutError):
            self.run_fake(f"{HANG} & wait", seconds=A_LOT, stop_after=1)

    def test_end_of_the_run(self):
        result, _ = self.run_fake(f"{VERIFIED}; {HANG}", seconds=A_LOT, left=2)
        self.assertEqual(result, ("none", "-"))

    def test_no_time_left(self):
        result, args = self.run_fake(VERIFIED, left=1 / 2)
        self.assertEqual(result, ("none", "-"))
        self.assertIsNone(args)


class MainTest(unittest.TestCase):
    def exit_code(self, proof, canary):
        verdicts = {PROOF: proof, CANARY: canary}
        with (
            mock.patch.multiple(
                verify,
                check_version=mock.Mock(),
                find_files=mock.Mock(return_value=[Path("CryticProofs.sol")]),
                build=mock.Mock(),
                get_functions=mock.Mock(return_value=[CANARY, PROOF]),
                run_echidna=mock.AsyncMock(side_effect=lambda contract, function, *_: (verdicts[function], "1")),
            ),
            mock.patch("sys.argv", ["echidna-verify"]),
            redirect_stdout(io.StringIO()),
        ):
            try:
                verify.main()
            except SystemExit as error:
                return error.code
        return 0

    def test_exit_code(self):
        self.assertEqual(self.exit_code("verified", "failed!"), 0)
        for verdict in ("failed!", "passed!", "passing", "none"):
            with self.subTest(proof=verdict):
                self.assertEqual(self.exit_code(verdict, "failed!"), 1)
        for verdict in ("verified", "passed!", "passing", "elsewhere", "none"):
            with self.subTest(canary=verdict):
                self.assertEqual(self.exit_code("verified", verdict), 1)


if __name__ == "__main__":
    unittest.main()
