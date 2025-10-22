// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

import "./RewardNFT.sol";
import "./ReputationManager.sol";

contract ProjectFactory is ReentrancyGuard, Ownable {
    enum MilestoneStatus { Pending, Proposed, Completed }

    struct Milestone {
        string name;
        uint256 amount;
        bool released;
        bool completed;
        MilestoneStatus status;
        string proofURI;
        uint256 agreeCount;
        uint256 disagreeCount; // 🔥 baru: untuk hitung penolakan
        uint256 totalVotes;
        mapping(address => bool) hasVoted;
    }

    struct Project {
        address creator;
        string title;
        uint256 targetAmount;
        uint256 totalRaised;
        bool allMilestonesReleased;
        string rewardURI;
        mapping(uint256 => Milestone) milestones;
        uint8 milestoneCount;
        address[] supporters;
        mapping(address => bool) isSupporter;
    }

    RewardNFT public rewardNFT;
    ReputationManager public reputationManager;

    uint256 public projectCount;
    mapping(uint256 => Project) private projects;
    mapping(uint256 => mapping(address => uint256)) public contributions;

    uint256 public constant FEE_NUMERATOR = 25;
    uint256 public constant FEE_DENOMINATOR = 1025;
    address public feeReceiver;

    // EVENTS
    event ProjectCreated(uint256 indexed projectId, address indexed creator, string title, uint256 targetAmount);
    event MilestoneCreated(uint256 indexed projectId, uint256 index, string name, uint256 amount);
    event ProjectSupported(uint256 indexed projectId, address indexed supporter, uint256 acceptedAmount);
    event FeePaid(address indexed supporter, uint256 feeAmount);
    event MilestoneReleased(uint256 indexed projectId, uint256 index, uint256 amount);
    event MilestoneProposed(uint256 indexed projectId, uint256 index, string proofURI);
    event MilestoneVoted(uint256 indexed projectId, uint256 index, address voter, bool agree);
    event MilestoneCompleted(uint256 indexed projectId, uint256 index);
    event MilestoneReset(uint256 indexed projectId, uint256 index); // untuk reset akibat penolakan
    event AllFundsReleased(uint256 indexed projectId);

    constructor(address _rewardNFT, address _reputationManager, address _owner)
        Ownable(_owner)
    {
        rewardNFT = RewardNFT(_rewardNFT);
        reputationManager = ReputationManager(_reputationManager);
        feeReceiver = _owner;
    }

    // ------------------------------------------------
    // Buat proyek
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
        p.rewardURI = _rewardURI;
        p.milestoneCount = 3;

        for (uint8 i = 0; i < 3; i++) {
            Milestone storage m = p.milestones[i];
            m.name = _milestoneNames[i];
            m.amount = _milestoneAmounts[i];
            m.status = MilestoneStatus.Pending;
            emit MilestoneCreated(projectCount, i, _milestoneNames[i], _milestoneAmounts[i]);
        }

        emit ProjectCreated(projectCount, msg.sender, _title, _targetAmount);
    }

    // ------------------------------------------------
    // Support project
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
        require(feeReceiver != address(0), "Fee receiver not set");

        uint256 fee = (msg.value * FEE_NUMERATOR) / FEE_DENOMINATOR;
        uint256 netAmount = msg.value - fee;

        (bool feeSent, ) = payable(feeReceiver).call{value: fee}("");
        require(feeSent, "Fee transfer failed");
        emit FeePaid(msg.sender, fee);

        uint256 newTotal = p.totalRaised + netAmount;
        uint256 accepted;
        uint256 excess;

        if (newTotal > p.targetAmount) {
            excess = newTotal - p.targetAmount;
            accepted = netAmount - excess;
            if (accepted > 0) {
                p.totalRaised += accepted;
                contributions[_projectId][msg.sender] += accepted;
            }
            if (excess > 0) {
                (bool refundSuccess, ) = payable(msg.sender).call{value: excess}("");
                require(refundSuccess, "Refund failed");
            }
        } else {
            accepted = netAmount;
            p.totalRaised = newTotal;
            contributions[_projectId][msg.sender] += accepted;
        }

        if (!p.isSupporter[msg.sender]) {
            p.supporters.push(msg.sender);
            p.isSupporter[msg.sender] = true;
        }

        if (accepted > 0) {
            rewardNFT.mintSupportNFT(msg.sender, p.rewardURI);
            reputationManager.updateScore(msg.sender, _projectId, accepted);
            emit ProjectSupported(_projectId, msg.sender, accepted);
        } else {
            emit ProjectSupported(_projectId, msg.sender, 0);
        }
    }

    // ------------------------------------------------
    // Release milestone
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

        if (_milestoneIndex == p.milestoneCount - 1) {
            p.allMilestonesReleased = true;
            emit AllFundsReleased(_projectId);
        }
    }

    // ------------------------------------------------
    // Proposal milestone selesai
    // ------------------------------------------------
    function proposeMilestoneCompletion(uint256 _projectId, uint8 _milestoneIndex, string memory _proofURI) external {
        Project storage p = projects[_projectId];
        require(msg.sender == p.creator, "Only creator");
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");
        require(p.totalRaised >= p.targetAmount, "Project not fully funded");

        Milestone storage m = p.milestones[_milestoneIndex];
        require(m.released, "Milestone not released");
        require(!m.completed, "Already completed");
        require(m.status == MilestoneStatus.Pending, "Already proposed");

        m.status = MilestoneStatus.Proposed;
        m.proofURI = _proofURI;

        emit MilestoneProposed(_projectId, _milestoneIndex, _proofURI);
    }

    // ------------------------------------------------
    // Voting milestone selesai / ditolak
    // ------------------------------------------------
    function voteMilestoneCompletion(uint256 _projectId, uint8 _milestoneIndex, bool _agree) external {
        Project storage p = projects[_projectId];
        require(p.isSupporter[msg.sender], "Not a supporter");
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");

        Milestone storage m = p.milestones[_milestoneIndex];
        require(m.status == MilestoneStatus.Proposed, "Not in voting phase");
        require(!m.hasVoted[msg.sender], "Already voted");

        m.hasVoted[msg.sender] = true;
        m.totalVotes += 1;

        if (_agree) {
            m.agreeCount += 1;
        } else {
            m.disagreeCount += 1;
        }

        emit MilestoneVoted(_projectId, _milestoneIndex, msg.sender, _agree);

        uint256 totalSupporters = p.supporters.length;
        uint256 agreePercent = (m.agreeCount * 100) / totalSupporters;
        uint256 disagreePercent = (m.disagreeCount * 100) / totalSupporters;

        // ✅ jika ≥50% setuju → milestone selesai
        if (agreePercent >= 50) {
            m.status = MilestoneStatus.Completed;
            m.completed = true;
            emit MilestoneCompleted(_projectId, _milestoneIndex);
        }
        // ❌ jika ≥50% menolak → reset ke Pending (creator bisa ajukan ulang)
        else if (disagreePercent >= 50) {
            m.status = MilestoneStatus.Pending;
            m.proofURI = "";
            m.agreeCount = 0;
            m.disagreeCount = 0;
            m.totalVotes = 0;
            emit MilestoneReset(_projectId, _milestoneIndex);
        }
    }

    // ------------------------------------------------
    // GETTER
    // ------------------------------------------------
    function getProject(uint256 _projectId)
        external
        view
        returns (address, string memory, uint256, uint256, bool)
    {
        Project storage p = projects[_projectId];
        return (p.creator, p.title, p.targetAmount, p.totalRaised, p.allMilestonesReleased);
    }

    function getMilestone(uint256 _projectId, uint8 _index)
        external
        view
        returns (
            string memory,
            uint256,
            bool,
            bool,
            uint8,
            string memory,
            uint256,
            uint256,
            uint256
        )
    {
        Milestone storage m = projects[_projectId].milestones[_index];
        return (
            m.name,
            m.amount,
            m.released,
            m.completed,
            uint8(m.status),
            m.proofURI,
            m.agreeCount,
            m.disagreeCount,
            m.totalVotes
        );
    }

    function getProjectRewardURI(uint256 _projectId) external view returns (string memory) {
        return projects[_projectId].rewardURI;
    }
}
