// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

contract ReputationManager is Ownable {
    // skor per project: projectId => (supporter => score)
    mapping(uint256 => mapping(address => uint256)) public projectScores;
    // total agregat per supporter (semua project)
    mapping(address => uint256) public totalScore;

    // tier per project: 1 = Bronze, 2 = Silver, 3 = Gold
    enum Tier { None, Bronze, Silver, Gold }
    mapping(uint256 => mapping(address => Tier)) public supporterTier;

    // address project factory yang berhak update
    address public factory;

    event FactorySet(address indexed factory);
    event ProjectScoreUpdated(uint256 indexed projectId, address indexed supporter, uint256 newProjectScore);
    event TotalScoreUpdated(address indexed supporter, uint256 newTotalScore);
    event SupporterTierUpdated(uint256 indexed projectId, address indexed supporter, Tier newTier);

    constructor(address ownerAddress) Ownable(ownerAddress) {}

    modifier onlyFactory() {
        require(msg.sender == factory, "Not factory");
        _;
    }

    function setFactory(address _factory) external onlyOwner {
        factory = _factory;
        emit FactorySet(_factory);
    }

    /**
     * @dev Dipanggil dari ProjectFactory ketika supporter mendukung sebuah project.
     * @param supporter Alamat supporter
     * @param projectId ID project
     * @param amount Jumlah ETH yang dikontribusikan
     * @param targetAmount Target total project untuk menentukan tier
     */
    function updateScore(
        address supporter,
        uint256 projectId,
        uint256 amount,
        uint256 targetAmount
    ) external onlyFactory {
        // update per-project score
        projectScores[projectId][supporter] += amount;
        emit ProjectScoreUpdated(projectId, supporter, projectScores[projectId][supporter]);

        // update total agregat score
        totalScore[supporter] += amount;
        emit TotalScoreUpdated(supporter, totalScore[supporter]);

        // hitung persentase kontribusi untuk menentukan tier
        uint256 percentage = (projectScores[projectId][supporter] * 100) / targetAmount;
        Tier newTier;

        if (percentage >= 30) {
            newTier = Tier.Gold;
        } else if (percentage >= 20) {
            newTier = Tier.Silver;
        } else {
            newTier = Tier.Bronze;
        }

        supporterTier[projectId][supporter] = newTier;
        emit SupporterTierUpdated(projectId, supporter, newTier);
    }

    // getter helper
    function getProjectScore(uint256 projectId, address supporter) external view returns (uint256) {
        return projectScores[projectId][supporter];
    }

    function getTotalScore(address supporter) external view returns (uint256) {
        return totalScore[supporter];
    }

    function getSupporterTier(uint256 projectId, address supporter) external view returns (Tier) {
        return supporterTier[projectId][supporter];
    }
}
