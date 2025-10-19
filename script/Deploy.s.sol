// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/RewardNFT.sol";
import "../src/ReputationManager.sol";
import "../src/ProjectFactory.sol";

contract DeployScript is Script {
    function run() external {
        // Ambil private key dari environment variable (lebih aman)
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);

        console.log("Deploying contracts from:", deployer);

        //  Deploy RewardNFT
        RewardNFT rewardNFT = new RewardNFT(
            "CreatiFi Soulbound",
            "CFI",
            deployer
        );
        console.log(" RewardNFT deployed at:", address(rewardNFT));

        // Deploy ReputationManager
        ReputationManager reputationManager = new ReputationManager(deployer);
        console.log(" ReputationManager deployed at:", address(reputationManager));

        // Deploy ProjectFactory
        ProjectFactory factory = new ProjectFactory(
            address(rewardNFT),
            address(reputationManager),
            deployer
        );
        console.log(" ProjectFactory deployed at:", address(factory));

        // Set permission factory sebagai minter di RewardNFT
        rewardNFT.setMinter(address(factory), true);
        console.log("Factory authorized as NFT minter");

        // Set permission factory di ReputationManager
        reputationManager.setFactory(address(factory));
        console.log("Factory linked to ReputationManager");

        vm.stopBroadcast();
    }
}
