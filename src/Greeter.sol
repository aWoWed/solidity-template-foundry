// SPDX-License-Identifier: MIT
pragma solidity 0.8.36;

/// @notice Thrown by `throwError` to demonstrate custom error handling.
error GreeterError();

/// @title Greeter
/// @notice Sample contract demonstrating a minimal storage getter/setter and a custom error.
contract Greeter {
    string private _greeting;

    /// @notice Emitted whenever the greeting is updated.
    /// @param oldGreeting The greeting before the update.
    /// @param newGreeting The greeting after the update.
    event GreetingChanged(string oldGreeting, string newGreeting);

    constructor(string memory greeting) {
        _greeting = greeting;
    }

    /// @notice Returns the current greeting.
    function getGreeting() public view returns (string memory) {
        return _greeting;
    }

    /// @notice Updates the greeting.
    /// @param greeting The new greeting to store.
    function setGreeting(string memory greeting) public {
        emit GreetingChanged(_greeting, greeting);
        _greeting = greeting;
    }

    /// @notice Always reverts with `GreeterError`, for testing error-handling paths.
    function throwError() external pure {
        revert GreeterError();
    }
}
