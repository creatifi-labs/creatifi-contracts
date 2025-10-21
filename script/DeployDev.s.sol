// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/RewardNFT.sol";
import "../src/CampaignFactory.sol";
import "../src/mocks/MockXellarVerifier.sol";

contract DeployDev is Script {
    function run() external {
        // env keys
        uint256 adminPk   = vm.envUint("PRIVATE_KEY_ADMIN");
        uint256 creatorPk = vm.envUint("PRIVATE_KEY_CREATOR");

        address admin     = vm.addr(adminPk);
        address creator   = vm.addr(creatorPk);
        address feeRecipient = address(0); // fee 0

        // --- deploy as admin ---
        vm.startBroadcast(adminPk);

        RewardNFT reward = new RewardNFT("", admin);
        MockXellarVerifier xellar = new MockXellarVerifier();
        CampaignFactory factory = new CampaignFactory(
            reward,
            xellar,
            admin,
            payable(feeRecipient),
            0 // feeBps = 0
        );

        reward.grantRole(reward.DEFAULT_ADMIN_ROLE(), address(factory));
        xellar.setVerified(creator, true);

        vm.stopBroadcast();

        // --- creator creates a campaign (uris kosong) ---
        vm.startBroadcast(creatorPk);

        uint96[] memory prices = new uint96[](1);
        prices[0] = 0.001 ether;

        uint32[] memory caps = new uint32[](1);
        caps[0] = 5;

        string[] memory uris = new string[](1);
        uris[0] = "";

        factory.createCampaign(
            prices,
            caps,
            uris,
            prices[0],                       // goal indikator
            uint64(block.timestamp + 30 days) // deadline
        );

        vm.stopBroadcast();
    }
}
