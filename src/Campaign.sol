// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {RewardNFT} from "./RewardNFT.sol";
import {IXellarVerifier} from "./interfaces/IXellarVerifier.sol";

/// @title Campaign
/// @notice Kontrak kampanye individual: kelola tier, kontribusi, dan mint reward.
/// @dev    Sederhana: dana langsung ke kreator (minus fee platform), tanpa escrow/royalti.
contract Campaign is AccessControl {
    bytes32 public constant CREATOR_ROLE = keccak256("CREATOR_ROLE");

    enum Status { Draft, Open, Closed, Cancelled }

    struct Tier {
        uint96 price;   // harga per 1 unit (dalam native coin)
        uint32 cap;     // batas maksimum unit terjual (0 = tak terbatas)
        uint32 sold;    // jumlah terjual
        string uri;     // URI reward untuk tier ini (IPFS / HTTPS gateway)
    }

    RewardNFT public immutable rewardNFT;
    IXellarVerifier public immutable verifier;

    address public immutable factory;     // untuk pembatasan hak administratif
    address payable public creator;       // penerima dana
    address payable public feeRecipient;  // penerima biaya platform

    uint96 public feeBps;                 // basis poin biaya platform (0..10000)
    uint64 public deadline;               // batas waktu kampanye (unix)
    uint256 public goal;                  // target dana (indikatif)

    Status public status;
    uint256 public campaignId;
    Tier[] public tiers;

    event Opened();
    event Closed();
    event Cancelled();
    event Contributed(address indexed backer, uint256 indexed tierId, uint256 quantity, uint256 amount);
    event TierURIUpdated(uint256 indexed tierId, string newUri);

    error NotOpen();
    error OverCap();
    error WrongValue();
    error PastDeadline();
    error NotVerified();

    modifier onlyCreator() {
        _checkRole(CREATOR_ROLE);
        _;
    }

    modifier onlyFactory() {
        require(msg.sender == factory, "NotFactory");
        _;
    }

    constructor(
        uint256 _campaignId,
        address _creator,
        address payable _feeRecipient,
        uint96 _feeBps,
        uint64 _deadline,
        uint256 _goal,
        RewardNFT _rewardNFT,
        IXellarVerifier _verifier,
        uint96[] memory prices,
        uint32[] memory caps,
        string[] memory uris
    ) {
        require(address(_rewardNFT) != address(0), "NFT0");
        require(address(_verifier) != address(0), "VER0");
        require(_creator != address(0), "CR0");
        require(_feeBps <= 10_000, "FEE");
        require(prices.length == caps.length && caps.length == uris.length, "LEN");

        factory = msg.sender;
        rewardNFT = _rewardNFT;
        verifier = _verifier;

        campaignId = _campaignId;
        creator = payable(_creator);
        feeRecipient = _feeRecipient;
        feeBps = _feeBps;
        deadline = _deadline;
        goal = _goal;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender); // factory sebagai admin awal
        _grantRole(CREATOR_ROLE, _creator);

        // Inisialisasi tier
        for (uint256 i = 0; i < prices.length; i++) {
            tiers.push(Tier({
                price: prices[i],
                cap: caps[i],
                sold: 0,
                uri: uris[i]
            }));
        }

        status = Status.Open;
        emit Opened();
    }

    /// @notice Kontribusi pada tier tertentu, mint reward NFT, kirim dana ke kreator (potong fee).
    function contribute(uint256 tierId, uint256 quantity) external payable {
        if (status != Status.Open) revert NotOpen();
        if (block.timestamp > deadline) revert PastDeadline();
        if (!verifier.isVerified(creator)) revert NotVerified(); // kreator wajib terverifikasi
        // (Supporter tidak wajib terverifikasi untuk reward-based non-financial)

        Tier storage t = tiers[tierId];
        uint256 cost = uint256(t.price) * quantity;
        if (msg.value != cost) revert WrongValue();

        // Cek cap (0 = unlimited)
        if (t.cap != 0 && (t.sold + uint32(quantity) > t.cap)) revert OverCap();
        t.sold += uint32(quantity);

        // Mint reward NFT: id = encode(campaignId, tierId)
        uint256 tokenId = _tokenId(campaignId, tierId);
        rewardNFT.mint(msg.sender, tokenId, quantity, "");
        // Set URI per-id (sekali cukup; boleh di-update oleh creator)
        if (bytes(rewardNFT.uri(tokenId)).length == 0 && bytes(t.uri).length != 0) {
            // safe attempt; jika base-uri non-empty, uri(tokenId) mungkin tak kosong — itu tidak masalah.
            try rewardNFT.setTokenURI(tokenId, t.uri) {} catch {}
        }

        // Distribusi dana: fee platform + sisa ke kreator
        uint256 fee = (msg.value * feeBps) / 10_000;
        uint256 toCreator = msg.value - fee;

        // Effects-before-Interactions done; sekarang transfer
        if (fee > 0 && feeRecipient != address(0)) {
            (bool okF, ) = feeRecipient.call{value: fee}("");
            require(okF, "FEE_XFER");
        }
        (bool okC, ) = creator.call{value: toCreator}("");
        require(okC, "CRE_XFER");

        emit Contributed(msg.sender, tierId, quantity, msg.value);
    }

    /// @notice Creator mengubah URI reward tier (mis. upgrade status "Completed").
    function updateTierURI(uint256 tierId, string calldata newUri) external onlyCreator {
        tiers[tierId].uri = newUri;
        uint256 tokenId = _tokenId(campaignId, tierId);
        rewardNFT.setTokenURI(tokenId, newUri);
        emit TierURIUpdated(tierId, newUri);
    }

    /// @notice Tutup kampanye secara manual (mis. target terpenuhi lebih cepat).
    function close() external onlyCreator {
        status = Status.Closed;
        emit Closed();
    }

    /// @notice Batalkan kampanye (tanpa mekanisme refund on-chain pada MVP ini).
    function cancel() external onlyCreator {
        status = Status.Cancelled;
        emit Cancelled();
    }

    /// @notice Ambil jumlah tier.
    function tiersCount() external view returns (uint256) {
        return tiers.length;
    }

    /// @dev Pengkodean id: 256-bit = [campaignId(128 bits) | tierId(128 bits)]
    function _tokenId(uint256 _cid, uint256 _tid) internal pure returns (uint256) {
        require(_cid < type(uint128).max && _tid < type(uint128).max, "ID_Overflow");
        return (_cid << 128) | _tid;
    }
}
