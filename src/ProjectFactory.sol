// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

import "./RewardNFT.sol";
import "./ReputationManager.sol";

contract ProjectFactory is ReentrancyGuard, Ownable {
    struct Milestone {
        string name;
        uint256 amount;
        bool released;
        bool completed;
    }

    struct Project {
        address creator;
        string title;
        uint256 targetAmount;
        uint256 totalRaised;
        bool allMilestonesReleased;
        // reward URI standar untuk semua supporter di proyek ini
        string rewardURI;
        mapping(uint256 => Milestone) milestones;
        uint8 milestoneCount;
    }

    RewardNFT public rewardNFT;
    ReputationManager public reputationManager;

    uint256 public projectCount;
    mapping(uint256 => Project) private projects;
    mapping(uint256 => mapping(address => uint256)) public contributions;

    event ProjectCreated(uint256 indexed projectId, address indexed creator, string title, uint256 targetAmount);
    event MilestoneCreated(uint256 indexed projectId, uint256 index, string name, uint256 amount);
    event ProjectSupported(uint256 indexed projectId, address indexed supporter, uint256 acceptedAmount);
    event MilestoneReleased(uint256 indexed projectId, uint256 index, uint256 amount);
    event MilestoneCompleted(uint256 indexed projectId, uint256 index);
    event AllFundsReleased(uint256 indexed projectId);

    constructor(address _rewardNFT, address _reputationManager, address _owner) Ownable(_owner) {
        rewardNFT = RewardNFT(_rewardNFT);
        reputationManager = ReputationManager(_reputationManager);
    }

    // ------------------------------------------------
    // Buat proyek + milestone + rewardURI (standar per proyek)
    // ------------------------------------------------
    function createProject(
        string memory _title,
        uint256 _targetAmount,
        string[3] memory _milestoneNames,
        uint256[3] memory _milestoneAmounts,
        string memory _rewardURI
    ) external {
        require(_targetAmount > 0, "Target must be > 0");
        require(
            _milestoneAmounts[0] + _milestoneAmounts[1] + _milestoneAmounts[2] == _targetAmount,
            "Milestones total != target"
        );

        projectCount++;
        Project storage p = projects[projectCount];
        p.creator = msg.sender;
        p.title = _title;
        p.targetAmount = _targetAmount;
        p.totalRaised = 0;
        p.allMilestonesReleased = false;
        p.milestoneCount = 3;
        p.rewardURI = _rewardURI;

        for (uint8 i = 0; i < 3; i++) {
            p.milestones[i] = Milestone({
                name: _milestoneNames[i],
                amount: _milestoneAmounts[i],
                released: false,
                completed: false
            });
            emit MilestoneCreated(projectCount, i, _milestoneNames[i], _milestoneAmounts[i]);
        }

        emit ProjectCreated(projectCount, msg.sender, _title, _targetAmount);
    }

    // ------------------------------------------------
    // Dukung proyek (supporter tidak mengirim rewardURI lagi)
    // ------------------------------------------------
    function supportProject(uint256 _projectId)
        external
        payable
        nonReentrant
    {
        Project storage p = projects[_projectId];
        require(p.creator != address(0), "Project not found");
        require(!p.allMilestonesReleased, "Project already finished");
        require(msg.value > 0, "No ETH sent");

        uint256 newTotal = p.totalRaised + msg.value;
        uint256 accepted;
        uint256 excess;

        // Jika melebihi target, kembalikan kelebihannya ke supporter
        if (newTotal > p.targetAmount) {
            excess = newTotal - p.targetAmount;
            accepted = msg.value - excess;

            // hanya terima hingga target
            if (accepted > 0) {
                p.totalRaised += accepted;
                contributions[_projectId][msg.sender] += accepted;
            }

            // refund kelebihan (jika ada)
            if (excess > 0) {
                (bool refundSuccess, ) = payable(msg.sender).call{value: excess}("");
                require(refundSuccess, "Refund failed");
            }
        } else {
            // kalau belum sampai target, terima penuh
            accepted = msg.value;
            p.totalRaised = newTotal;
            contributions[_projectId][msg.sender] += accepted;
        }

        // mint NFT & update reputasi hanya jika ada accepted > 0
        if (accepted > 0) {
            // gunakan rewardURI yang ditetapkan creatornya saat createProject
            rewardNFT.mintSupportNFT(msg.sender, p.rewardURI);

            // update skor reputasi dengan jumlah yang diterima (accepted)
            reputationManager.updateScore(msg.sender, _projectId, accepted);

            emit ProjectSupported(_projectId, msg.sender, accepted);
        } else {
            // jika accepted == 0, tidak ada perubahan funding; tidak mint, tidak update reputasi
            emit ProjectSupported(_projectId, msg.sender, 0);
        }
    }

    // ------------------------------------------------
    // Pencairan milestone (bertahap)
    // ------------------------------------------------
    function releaseMilestone(uint256 _projectId, uint8 _milestoneIndex) external nonReentrant {
        Project storage p = projects[_projectId];
        require(msg.sender == p.creator, "Only creator");
        require(p.totalRaised >= p.targetAmount, "Target not reached");
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");
        Milestone storage m = p.milestones[_milestoneIndex];
        require(!m.released, "Already released");
        if (_milestoneIndex > 0) {
            require(p.milestones[_milestoneIndex - 1].completed, "Previous milestone not done");
        }

        m.released = true;
        (bool sent, ) = p.creator.call{value: m.amount}("");
        require(sent, "Transfer failed");

        emit MilestoneReleased(_projectId, _milestoneIndex, m.amount);

        // Jika milestone terakhir sudah dicairkan
        if (_milestoneIndex == 2) {
            p.allMilestonesReleased = true;
            emit AllFundsReleased(_projectId);
        }
    }

    // ------------------------------------------------
    // Tandai milestone selesai
    // ------------------------------------------------
    function markMilestoneComplete(uint256 _projectId, uint8 _milestoneIndex) external {
        Project storage p = projects[_projectId];
        require(msg.sender == p.creator, "Only creator");
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");
        require(p.milestones[_milestoneIndex].released, "Milestone not yet released");
        require(!p.milestones[_milestoneIndex].completed, "Already marked complete");

        p.milestones[_milestoneIndex].completed = true;
        emit MilestoneCompleted(_projectId, _milestoneIndex);
    }

    // ------------------------------------------------
    // Ambil info proyek dan milestone
    // ------------------------------------------------
    function getProject(uint256 _projectId)
        external
        view
        returns (address, string memory, uint256, uint256, bool)
    {
        Project storage p = projects[_projectId];
        return (p.creator, p.title, p.targetAmount, p.totalRaised, p.allMilestonesReleased);
    }

    // tambahan: akses rewardURI per project
    function getProjectRewardURI(uint256 _projectId) external view returns (string memory) {
        return projects[_projectId].rewardURI;
    }

    function getMilestone(uint256 _projectId, uint8 _index)
        external
        view
        returns (string memory, uint256, bool, bool)
    {
        Milestone storage m = projects[_projectId].milestones[_index];
        return (m.name, m.amount, m.released, m.completed);
    }
}
