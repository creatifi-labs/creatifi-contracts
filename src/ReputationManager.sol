// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

contract ReputationManager is Ownable {
    mapping(address => uint256) public supporterScore;

    event ScoreUpdated(address indexed supporter, uint256 newScore);

    constructor(address ownerAddress) Ownable(ownerAddress) {}

    // hanya ProjectFactory yang boleh update skor
    modifier onlyFactory() {
        require(msg.sender == factory, "Not factory");
        _;
    }

    address public factory;

    function setFactory(address _factory) external onlyOwner {
        factory = _factory;
    }

    // update skor supporter
    function updateScore(address supporter, uint256 amount) external onlyFactory {
        supporterScore[supporter] += amount;
        emit ScoreUpdated(supporter, supporterScore[supporter]);
    }

    // ambil skor supporter
    function getScore(address supporter) external view returns (uint256) {
        return supporterScore[supporter];
    }
}
