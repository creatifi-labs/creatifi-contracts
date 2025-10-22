// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

contract ReputationManager is Ownable {
    // skor per project: projectId => (supporter => score)
    mapping(uint256 => mapping(address => uint256)) public projectScores;
    // total agregat per supporter (semua project)
    mapping(address => uint256) public totalScore;

    // address project factory yang berhak update
    address public factory;

    event FactorySet(address indexed factory);
    event ProjectScoreUpdated(uint256 indexed projectId, address indexed supporter, uint256 newProjectScore);
    event TotalScoreUpdated(address indexed supporter, uint256 newTotalScore);

    constructor(address ownerAddress) Ownable(ownerAddress) {}

    modifier onlyFactory() {
        require(msg.sender == factory, "Not factory");
        _;
    }

    function setFactory(address _factory) external onlyOwner {
        factory = _factory;
        emit FactorySet(_factory);
    }

    // update skor supporter untuk sebuah project (dipanggil dari ProjectFactory)
    // amount: jumlah ETH yang diterima dari support (atau bisa dijadikan weighting)
    function updateScore(address supporter, uint256 projectId, uint256 amount) external onlyFactory {
        // update per-project
        projectScores[projectId][supporter] += amount;
        emit ProjectScoreUpdated(projectId, supporter, projectScores[projectId][supporter]);

        // update total agregat
        totalScore[supporter] += amount;
        emit TotalScoreUpdated(supporter, totalScore[supporter]);
    }

    // getter helper
    function getProjectScore(uint256 projectId, address supporter) external view returns (uint256) {
        return projectScores[projectId][supporter];
    }

    function getTotalScore(address supporter) external view returns (uint256) {
        return totalScore[supporter];
    }
}
