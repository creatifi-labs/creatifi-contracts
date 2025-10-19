// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Import keamanan & otorisasi
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

// Import dua kontrak utama
import "./RewardNFT.sol";
import "./ReputationManager.sol";

contract ProjectFactory is ReentrancyGuard, Ownable {
    // -----------------------------
    // STRUKTUR DATA
    // -----------------------------

    struct Project {
        address creator;        // alamat pembuat proyek
        string title;           // nama atau judul proyek
        uint256 targetAmount;   // target pendanaan
        uint256 totalRaised;    // total ETH yang sudah terkumpul
        bool completed;         // status apakah proyek sudah ditutup
    }

    // kontrak eksternal yang digunakan
    RewardNFT public rewardNFT;
    ReputationManager public reputationManager;

    uint256 public projectCount; // penghitung total proyek
    mapping(uint256 => Project) public projects; // menyimpan semua proyek berdasarkan ID
    mapping(uint256 => mapping(address => uint256)) public contributions; // kontribusi supporter per proyek

    // -----------------------------
    // EVENTS
    // -----------------------------

    event ProjectCreated(uint256 indexed projectId, address indexed creator, string title, uint256 targetAmount);
    event ProjectSupported(uint256 indexed projectId, address indexed supporter, uint256 amount);
    event FundsWithdrawn(uint256 indexed projectId, address indexed creator, uint256 amount);

    // -----------------------------
    // KONSTRUKTOR
    // -----------------------------

    constructor(
        address _rewardNFT,
        address _reputationManager,
        address _owner
    ) Ownable(_owner) {
        rewardNFT = RewardNFT(_rewardNFT);
        reputationManager = ReputationManager(_reputationManager);
    }

    // -----------------------------
    // 1. BUAT PROYEK BARU
    // -----------------------------
    function createProject(string memory _title, uint256 _targetAmount) external {
        require(_targetAmount > 0, "Target must be > 0");

        projectCount++;
        projects[projectCount] = Project({
            creator: msg.sender,
            title: _title,
            targetAmount: _targetAmount,
            totalRaised: 0,
            completed: false
        });

        emit ProjectCreated(projectCount, msg.sender, _title, _targetAmount);
    }

    // -----------------------------
    // 2. SUPPORT PROYEK
    // -----------------------------
    function supportProject(uint256 _projectId, string memory _rewardURI)
        external
        payable
        nonReentrant
    {
        Project storage p = projects[_projectId];
        require(p.creator != address(0), "Project not found");
        require(!p.completed, "Project closed");
        require(msg.value > 0, "No ETH sent");

        // tambah jumlah dana yang terkumpul
        p.totalRaised += msg.value;
        contributions[_projectId][msg.sender] += msg.value;

        // mint NFT bukti dukungan
        rewardNFT.mintSupportNFT(msg.sender, _rewardURI);

        // update skor reputasi supporter
        reputationManager.updateScore(msg.sender, msg.value);

        emit ProjectSupported(_projectId, msg.sender, msg.value);
    }

    // -----------------------------
    // 3. PENARIKAN DANA KREATOR
    // -----------------------------
    function withdrawFunds(uint256 _projectId) external nonReentrant {
        Project storage p = projects[_projectId];
        require(p.creator == msg.sender, "Only creator can withdraw");
        require(!p.completed, "Already withdrawn");
        require(p.totalRaised >= p.targetAmount, "Target not reached");

        p.completed = true; // tandai proyek selesai

        // transfer semua dana ke kreator
        (bool sent, ) = p.creator.call{value: p.totalRaised}("");
        require(sent, "Transfer failed");

        emit FundsWithdrawn(_projectId, p.creator, p.totalRaised);
    }

    // -----------------------------
    // 4. CEK INFO PROYEK
    // -----------------------------
    function getProject(uint256 _projectId)
        external
        view
        returns (address, string memory, uint256, uint256, bool)
    {
        Project memory p = projects[_projectId];
        return (p.creator, p.title, p.targetAmount, p.totalRaised, p.completed);
    }
}
