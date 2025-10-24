// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";


import "./RewardNFT.sol";
import "./ReputationManager.sol";

contract ProjectFactory is ReentrancyGuard, Ownable {
    enum MilestoneStatus { Pending, Proposed, Completed }
    using EnumerableSet for EnumerableSet.UintSet;
    mapping(address => EnumerableSet.UintSet) private supportedProjects;


    struct Milestone {
        string name;
        uint256 amount;
        bool released;
        bool completed;
        MilestoneStatus status;
        string proofURI;
        uint256 agreeCount;
        uint256 disagreeCount;
        uint256 totalVotes;
        uint256 voteDeadline; // deadline voting (timestamp)
        bool finalized;       // apakah finalize sudah dilakukan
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

    // Fee 2.5%
    uint256 public constant FEE_NUMERATOR = 25;
    uint256 public constant FEE_DENOMINATOR = 1025;
    address public feeReceiver;

    // Voting period
    uint256 public constant VOTING_PERIOD = 5 days;

    // EVENTS
    event ProjectCreated(uint256 indexed projectId, address indexed creator, string title, uint256 targetAmount);
    event MilestoneCreated(uint256 indexed projectId, uint256 index, string name, uint256 amount);
    event ProjectSupported(uint256 indexed projectId, address indexed supporter, uint256 acceptedAmount);
    event FeePaid(address indexed supporter, uint256 feeAmount);
    event MilestoneReleased(uint256 indexed projectId, uint256 index, uint256 amount);
    event MilestoneProposed(uint256 indexed projectId, uint256 index, string proofURI, uint256 deadline);
    event MilestoneVoted(uint256 indexed projectId, uint256 index, address voter, bool agree);
    event MilestoneCompleted(uint256 indexed projectId, uint256 index);
    event MilestoneReset(uint256 indexed projectId, uint256 index);
    event MilestoneFinalized(uint256 indexed projectId, uint256 index, bool passed);
    event AllFundsReleased(uint256 indexed projectId);

    constructor(address _rewardNFT, address _reputationManager, address _owner)
        Ownable(_owner)
    {
        rewardNFT = RewardNFT(_rewardNFT);
        reputationManager = ReputationManager(_reputation_managerOrReplace(_reputationManager));
        feeReceiver = _owner;
    }

    // Helper to silence potential unused variable name in some setups (keeps code clear)
    function _reputation_managerOrReplace(address _addr) internal pure returns (address) {
        return _addr;
    }

    // ------------------------------------------------
    // Buat proyek + milestone + rewardURI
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
        p.rewardURI = _rewardURI;
        p.milestoneCount = 3;

        for (uint8 i = 0; i < 3; i++) {
            Milestone storage m = p.milestones[i];
            m.name = _milestoneNames[i];
            m.amount = _milestoneAmounts[i];
            m.status = MilestoneStatus.Pending;
            m.released = false;
            m.completed = false;
            m.voteDeadline = 0;
            m.finalized = false;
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
            supportedProjects[msg.sender].add(_projectId);

        } else {
            emit ProjectSupported(_projectId, msg.sender, 0);
        }
    }

    // ------------------------------------------------
    // Release milestone (transfer amount ke creator)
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
    // Proposal milestone selesai -> mulai voting window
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

        // reset any leftover votes (safe guard)
        _clearVotes(p, _milestoneIndex);

        m.status = MilestoneStatus.Proposed;
        m.proofURI = _proofURI;
        m.voteDeadline = block.timestamp + VOTING_PERIOD;
        m.finalized = false;

        emit MilestoneProposed(_projectId, _milestoneIndex, _proofURI, m.voteDeadline);
    }

    // ------------------------------------------------
    // Voting selama voting window
    // ------------------------------------------------
    function voteMilestoneCompletion(uint256 _projectId, uint8 _milestoneIndex, bool _agree) external {
        Project storage p = projects[_projectId];
        require(p.isSupporter[msg.sender], "Not a supporter");
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");

        Milestone storage m = p.milestones[_milestoneIndex];
        require(m.status == MilestoneStatus.Proposed, "Not in voting phase");
        require(block.timestamp <= m.voteDeadline, "Voting period ended");
        require(!m.hasVoted[msg.sender], "Already voted");
        require(!m.finalized, "Voting finalized");

        m.hasVoted[msg.sender] = true;
        m.totalVotes += 1;

        if (_agree) {
            m.agreeCount += 1;
        } else {
            m.disagreeCount += 1;
        }

        emit MilestoneVoted(_projectId, _milestoneIndex, msg.sender, _agree);

        // quick check for early-majority (optional)
        uint256 totalSupporters = p.supporters.length;
        if (totalSupporters > 0) {
            uint256 agreePercent = (m.agreeCount * 100) / totalSupporters;
            uint256 disagreePercent = (m.disagreeCount * 100) / totalSupporters;

            if (agreePercent >= 50) {
                // immediate pass
                m.status = MilestoneStatus.Completed;
                m.completed = true;
                m.finalized = true;
                emit MilestoneCompleted(_projectId, _milestoneIndex);
                emit MilestoneFinalized(_projectId, _milestoneIndex, true);
            } else if (disagreePercent >= 50) {
                // immediate reject -> reset
                _resetMilestoneAfterReject(p, _milestoneIndex);
                emit MilestoneFinalized(_projectId, _milestoneIndex, false);
            }
        }
    }

    // ------------------------------------------------
    // Finalize voting after deadline (anyone can call)
    // ------------------------------------------------
    function finalizeMilestoneVote(uint256 _projectId, uint8 _milestoneIndex) external {
        Project storage p = projects[_projectId];
        require(_milestoneIndex < p.milestoneCount, "Invalid milestone");

        Milestone storage m = p.milestones[_milestoneIndex];
        require(m.status == MilestoneStatus.Proposed, "Not in voting phase");
        require(block.timestamp >= m.voteDeadline, "Voting still active");
        require(!m.finalized, "Already finalized");

        uint256 totalSupporters = p.supporters.length;

        m.finalized = true;

        if (m.totalVotes == 0) {
            // no votes -> reset
            _resetMilestoneAfterReject(p, _milestoneIndex);
            emit MilestoneFinalized(_projectId, _milestoneIndex, false);
            return;
        }

        // majority check
        if (m.agreeCount * 100 > totalSupporters * 50) {
            // Mayoritas setuju
            m.status = MilestoneStatus.Completed;
            m.completed = true;
            emit MilestoneCompleted(_projectId, _milestoneIndex);
            emit MilestoneFinalized(_projectId, _milestoneIndex, true);
        } 
        else if (m.agreeCount * 100 == m.disagreeCount * 100) {
            // Seri --> reset
            _resetMilestoneAfterReject(p, _milestoneIndex);
            emit MilestoneFinalized(_projectId, _milestoneIndex, false);
        } 
        else {
            // Lebih banyak yang menolak --> reset
            _resetMilestoneAfterReject(p, _milestoneIndex);
            emit MilestoneFinalized(_projectId, _milestoneIndex, false);
        }
    }

    // internal helper: reset milestone votes and proof, clear hasVoted
    function _resetMilestoneAfterReject(Project storage p, uint8 _milestoneIndex) internal {
        Milestone storage m = p.milestones[_milestoneIndex];

        // clear vote markers for each supporter (gas-costly if supporters array large)
        for (uint256 i = 0; i < p.supporters.length; i++) {
            address voter = p.supporters[i];
            if (m.hasVoted[voter]) {
                m.hasVoted[voter] = false;
            }
        }

        m.status = MilestoneStatus.Pending;
        m.proofURI = "";
        m.agreeCount = 0;
        m.disagreeCount = 0;
        m.totalVotes = 0;
        m.voteDeadline = 0;
        m.finalized = false;
        m.completed = false;

        emit MilestoneReset(projectCount, _milestoneIndex);
    }

    // internal helper: clear vote counters & hasVoted (used before a fresh proposal)
    function _clearVotes(Project storage p, uint8 _milestoneIndex) internal {
        Milestone storage m = p.milestones[_milestoneIndex];
        if (m.totalVotes == 0 && m.agreeCount == 0 && m.disagreeCount == 0) {
            m.voteDeadline = 0;
            m.finalized = false;
            return;
        }

        for (uint256 i = 0; i < p.supporters.length; i++) {
            address voter = p.supporters[i];
            if (m.hasVoted[voter]) {
                m.hasVoted[voter] = false;
            }
        }
        m.agreeCount = 0;
        m.disagreeCount = 0;
        m.totalVotes = 0;
        m.voteDeadline = 0;
        m.finalized = false;
        m.proofURI = "";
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

    // now returns extra fields voteDeadline and finalized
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
            uint256,
            uint256,
            bool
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
            m.totalVotes,
            m.voteDeadline,
            m.finalized
        );
    }

    function getProjectRewardURI(uint256 _projectId) external view returns (string memory) {
        return projects[_projectId].rewardURI;
    }
    
    function getSupportedProjects(address _user) external view returns (uint256[] memory) {
        uint256 length = supportedProjects[_user].length();
        uint256[] memory ids = new uint256[](length);
        for (uint256 i = 0; i < length; i++) {
            ids[i] = supportedProjects[_user].at(i);
        }
        return ids;
    }
}
