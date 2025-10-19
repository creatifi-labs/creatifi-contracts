// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../interfaces/IXellarVerifier.sol";

contract MockXellarVerifier is IXellarVerifier {
    mapping(address => bool) private v;
    function setVerified(address user, bool ok) external { v[user] = ok; }
    function isVerified(address user) external view returns (bool) { return v[user]; }
}
