// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "lib/forge-std/src/Test.sol";

import {CampaignFactory} from "src/CampaignFactory.sol";
import {Campaign}       from "src/Campaign.sol";
import {RewardNFT}      from "src/RewardNFT.sol";
import {MockXellarVerifier} from "./mocks/MockXellarVerifier.sol";

contract CreatiFiTest is Test {
    // actors
    address internal admin;
    address payable internal feeRecipient;
    address internal creator;
    address internal backer1;
    address internal backer2;

    // system
    RewardNFT internal rewardNFT;
    MockXellarVerifier internal xellar;
    CampaignFactory internal factory;

    // params
    uint96 internal feeBps = 500; // 5%

    function setUp() public {
        // actors
        admin        = makeAddr("admin");
        feeRecipient = payable(makeAddr("feeRecipient"));
        creator      = makeAddr("creator");
        backer1      = makeAddr("backer1");
        backer2      = makeAddr("backer2");

        // deploy
        xellar    = new MockXellarVerifier();
        rewardNFT = new RewardNFT("ipfs://base/{id}.json", admin);
        factory   = new CampaignFactory(rewardNFT, xellar, admin, feeRecipient, feeBps);

        // ✅ grant DEFAULT_ADMIN_ROLE of RewardNFT to factory, as 'admin'
        vm.startPrank(admin);
        rewardNFT.grantRole(rewardNFT.DEFAULT_ADMIN_ROLE(), address(factory));
        vm.stopPrank();

        // (opsional) sanity check
        assertTrue(
            rewardNFT.hasRole(rewardNFT.DEFAULT_ADMIN_ROLE(), address(factory)),
            "factory must have DEFAULT_ADMIN_ROLE on RewardNFT"
        );
    }


    /* --------------------------- helpers --------------------------- */

function _arrays1(
    uint96 price,
    uint32 cap,
    string memory uri
)
    internal
    pure
    returns (uint96[] memory prices, uint32[] memory caps, string[] memory uris)
{
    prices = new uint96[](1);  
    caps = new uint32[](1);    
    uris = new string[](1);    
    prices[0] = price;
    caps[0] = cap;
    uris[0] = uri;
}

    function _createCampaignBasic(
        address creatorAddr,
        uint96 price,
        uint32 cap,
        uint64 deadline
    ) internal returns (address deployed) {
        (uint96[] memory prices, uint32[] memory caps, string[] memory uris) =
            _arrays1(price, cap, "ipfs://tier0.json");

        vm.prank(creatorAddr);
        deployed = factory.createCampaign(
            prices,
            caps,
            uris,
            uint256(price), // goal indikator
            deadline
        );
    }

    /* ----------------------------- tests --------------------------- */

    /// 1) createCampaign gagal saat creator belum diverifikasi Xellar
    function testCreateCampaignRevertsIfCreatorNotVerified() public {
        // default verifier false; tidak perlu set apa-apa
        (uint96[] memory prices, uint32[] memory caps, string[] memory uris) =
            _arrays1(uint96(1 ether), uint32(10), "ipfs://tier0.json");

        vm.expectRevert(CampaignFactory.NotVerified.selector);
        vm.prank(creator);
        factory.createCampaign(
            prices,
            caps,
            uris,
            1 ether,
            uint64(block.timestamp + 3 days)
        );
    }

    /// 2) createCampaign sukses saat creator terverifikasi
    function testCreateCampaignSuccessWhenVerified() public {
        xellar.setVerified(creator, true);

        (uint96[] memory prices, uint32[] memory caps, string[] memory uris) =
            _arrays1(uint96(1 ether), uint32(10), "ipfs://tier0.json");

        vm.prank(creator);
        address deployed = factory.createCampaign(
            prices,
            caps,
            uris,
            1 ether,
            uint64(block.timestamp + 7 days)
        );

        // count bertambah
        assertEq(factory.campaignsCount(), 1);

        // record struct benar
        (address campAddr, address creatorAddr) = factory.campaigns(0);
        assertEq(campAddr, deployed);
        assertEq(creatorAddr, creator);

        // factory sudah memberikan MINTER_ROLE ke campaign
        assertTrue(
            rewardNFT.hasRole(rewardNFT.MINTER_ROLE(), deployed),
            "Campaign should have MINTER_ROLE on RewardNFT"
        );
    }

    /// 3) contribute → mint NFT & transfer dana ke creator (dipotong fee)
    function testContributeMintsAndTransfers() public {
        xellar.setVerified(creator, true);

        // buat campaign dengan harga 1 ether, cap 10, deadline 7 hari
        address camp = _createCampaignBasic(
            creator, uint96(1 ether), uint32(10), uint64(block.timestamp + 7 days)
        );

        // siapkan saldo
        vm.deal(backer1, 10 ether);
        vm.deal(feeRecipient, 0);
        vm.deal(creator, 0);

        uint256 balCreator0 = creator.balance;
        uint256 balFee0 = feeRecipient.balance;

        // backer1 kontribusi 2 unit
        vm.prank(backer1);
        Campaign(camp).contribute{value: 2 ether}(0, 2);

        // tokenId = (campaignId << 128) | tierId = (0 << 128) | 0 = 0 (karena ini kampanye pertama)
        uint256 tokenId = 0;
        assertEq(rewardNFT.balanceOf(backer1, tokenId), 2, "NFT balance should be 2");

        // cek transfer dana: 2 ether, fee 5% = 0.1 ether, creator terima 1.9 ether
        uint256 expectedFee = (2 ether * feeBps) / 10_000; // = 0.1 ether
        uint256 expectedToCreator = 2 ether - expectedFee;

        assertEq(creator.balance, balCreator0 + expectedToCreator, "creator received");
        assertEq(feeRecipient.balance, balFee0 + expectedFee, "fee recipient received");
    }

    /// 4) cap & deadline terpakai
    function testCapAndDeadlineChecks() public {
        xellar.setVerified(creator, true);

        // --- cap test: cap = 1
        address camp1 = _createCampaignBasic(
            creator, uint96(1 ether), uint32(1), uint64(block.timestamp + 1 days)
        );

        vm.deal(backer1, 2 ether);
        vm.prank(backer1);
        Campaign(camp1).contribute{value: 1 ether}(0, 1); // ok

        // kontribusi kedua harus gagal OverCap
        vm.deal(backer2, 1 ether);
        vm.expectRevert(Campaign.OverCap.selector);
        vm.prank(backer2);
        Campaign(camp1).contribute{value: 1 ether}(0, 1);

        // --- deadline test: deadline sudah lewat
        address camp2 = _createCampaignBasic(
            creator, uint96(1 ether), uint32(10), uint64(block.timestamp - 1)
        );

        vm.deal(backer1, 1 ether);
        vm.expectRevert(Campaign.PastDeadline.selector);
        vm.prank(backer1);
        Campaign(camp2).contribute{value: 1 ether}(0, 1);
    }

    function testSoulboundBlocksTransfers() public {
    xellar.setVerified(creator, true);
    address camp = _createCampaignBasic(
        creator, uint96(1 ether), uint32(10), uint64(block.timestamp + 7 days)
    );

    vm.deal(backer1, 1 ether);
    vm.prank(backer1);
    Campaign(camp).contribute{value: 1 ether}(0, 1);

    uint256 tokenId = 0; // kampanye pertama, tier 0

    // coba approval → harus revert
    vm.expectRevert(RewardNFT.Soulbound.selector);
    vm.prank(backer1);
    rewardNFT.setApprovalForAll(backer2, true);

    // coba transfer → harus revert
    vm.expectRevert(RewardNFT.Soulbound.selector);
    vm.prank(backer1);
    rewardNFT.safeTransferFrom(backer1, backer2, tokenId, 1, "");

    // burn oleh pemegang (opsional, jika burn() diaktifkan)
    vm.prank(backer1);
    RewardNFT(address(rewardNFT)).burn(tokenId, 1);
    assertEq(rewardNFT.balanceOf(backer1, tokenId), 0);
}

}
