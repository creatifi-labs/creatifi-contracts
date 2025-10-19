// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/Campaign.sol";
import "../src/CampaignFactory.sol";

contract ContributeDev is Script {
    function run() external {
        uint256 backerPk = vm.envUint("PRIVATE_KEY_BACKER");
        address factoryAddr = vm.envAddress("FACTORY_ADDRESS");
        uint256 campaignIndex = vm.envUint("CAMPAIGN_INDEX"); // biasanya 0 saat pertama

        CampaignFactory factory = CampaignFactory(factoryAddr);
        (address campAddr, ) = factory.campaigns(campaignIndex);

        vm.startBroadcast(backerPk);
        // tier 0, quantity 1, price = 0.001 ether (samakan dengan deploy)
        Campaign(campAddr).contribute{value: 0.001 ether}(0, 1);
        vm.stopBroadcast();
    }
}
