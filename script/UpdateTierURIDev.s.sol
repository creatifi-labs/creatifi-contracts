// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/CampaignFactory.sol";
import "../src/Campaign.sol";

contract UpdateTierURIDev is Script {
    function run() external {
        uint256 creatorPk = vm.envUint("PRIVATE_KEY_CREATOR");
        address factoryAddr = vm.envAddress("FACTORY_ADDRESS");
        uint256 campaignIndex = vm.envUint("CAMPAIGN_INDEX"); // 0 jika kampanye pertama
        uint256 tierId = vm.envUint("TIER_ID");               // 0 untuk tier pertama
        string memory newUri = vm.envString("NEW_URI");       // ex: ipfs://bafy.../tier-0.json

        CampaignFactory factory = CampaignFactory(factoryAddr);
        (address campAddr, ) = factory.campaigns(campaignIndex);

        vm.startBroadcast(creatorPk);
        Campaign(campAddr).updateTierURI(tierId, newUri);
        vm.stopBroadcast();
    }
}
