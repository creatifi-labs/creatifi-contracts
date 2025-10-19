// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../src/interfaces/IXellarVerifier.sol";

contract MockXellarVerifier is IXellarVerifier {
    mapping(address => bool) private _verified;

    function setVerified(address user, bool v) external {
        _verified[user] = v;
    }

    function isVerified(address user) external view returns (bool) {
        return _verified[user];
    }
}
