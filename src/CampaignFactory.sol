// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {RewardNFT} from "./RewardNFT.sol";
import {Campaign} from "./Campaign.sol";
import {IXellarVerifier} from "./interfaces/IXellarVerifier.sol";

/// @title CampaignFactory
/// @notice Mendaftarkan kampanye baru; enforce verifikasi kreator lewat Xellar.
contract CampaignFactory is AccessControl {
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    struct CampaignInfo {
        address campaign;
        address creator;
    }

    RewardNFT public immutable rewardNFT;
    IXellarVerifier public immutable verifier;

    address payable public feeRecipient;
    uint96 public feeBps; // 0..10000

    CampaignInfo[] public campaigns;

    event CampaignCreated(uint256 indexed id, address indexed campaign, address indexed creator);
    event FeeParamsUpdated(address feeRecipient, uint96 feeBps);

    error NotVerified();

    constructor(
        RewardNFT _rewardNFT,
        IXellarVerifier _verifier,
        address admin,
        address payable _feeRecipient,
        uint96 _feeBps
    ) {
        require(address(_rewardNFT) != address(0), "NFT0");
        require(address(_verifier) != address(0), "VER0");
        require(_feeBps <= 10_000, "FEE");

        rewardNFT = _rewardNFT;
        verifier = _verifier;

        feeRecipient = _feeRecipient;
        feeBps = _feeBps;

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(OPERATOR_ROLE, admin);
    }

    /// @notice Buat kampanye baru untuk msg.sender (kreator).
    /// @param prices  harga per tier
    /// @param caps    batas unit per tier (0=unlimited)
    /// @param uris    URI per tier (IPFS/HTTPS)
    /// @param goal    target (indikatif)
    /// @param deadline unix time batas
    function createCampaign(
        uint96[] calldata prices,
        uint32[] calldata caps,
        string[] calldata uris,
        uint256 goal,
        uint64 deadline
    ) external returns (address deployed) {
        // Kreator harus lulus verifikasi Xellar (registry on-chain)
        if (!verifier.isVerified(msg.sender)) revert NotVerified();

        uint256 id = campaigns.length;

        Campaign c = new Campaign(
            id,
            msg.sender,
            feeRecipient,
            feeBps,
            deadline,
            goal,
            rewardNFT,
            verifier,
            prices,
            caps,
            uris
        );

        // Berikan hak mint/URI ke kontrak kampanye
        rewardNFT.grantRole(rewardNFT.MINTER_ROLE(), address(c));

        campaigns.push(CampaignInfo({campaign: address(c), creator: msg.sender}));
        emit CampaignCreated(id, address(c), msg.sender);
        return address(c);
    }

    /// @notice Ubah parameter biaya platform (opsional, sederhana).
    function setFeeParams(address payable _feeRecipient, uint96 _feeBps)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        require(_feeBps <= 10_000, "FEE");
        feeRecipient = _feeRecipient;
        feeBps = _feeBps;
        emit FeeParamsUpdated(_feeRecipient, _feeBps);
    }

    function campaignsCount() external view returns (uint256) {
        return campaigns.length;
    }
}
