// SPDX-License-Identifier: MIT
pragma solidity 0.8.36;

import { Script, console } from "forge-std/Script.sol";
import { Greeter } from "../src/Greeter.sol";

/// @notice Deploys Greeter. Reads PRIVATE_KEY and (optionally) GREETING from the environment.
contract GreeterScript is Script {
    function run() external returns (Greeter greeter) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        string memory greeting = vm.envOr("GREETING", string("Hello world!"));

        vm.startBroadcast(deployerPrivateKey);
        greeter = new Greeter(greeting);
        vm.stopBroadcast();

        console.log("Greeter deployed to:", address(greeter));
        console.log("Greeting:", greeting);
    }
}
