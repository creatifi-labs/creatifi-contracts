## Get All Projects:
```bash
for ($i = 1; $i -le (cast call $env:FACTORY_ADDR "projectCount()(uint256)" --rpc-url $env:RPC_URL); $i++) {
    cast call $env:FACTORY_ADDR "getProject(uint256)(address,string,uint256,uint256,bool)" $i --rpc-url $env:RPC_URL --json
}
```
    cast call $env:FACTORY_ADDR "getProject(uint256)(address,string,uint256,uint256,bool)" 2 --rpc-url $env:RPC_URL --json


## Create Project:
```bash
cast send $env:FACTORY_ADDR "createProject(string,uint256,string[3],uint256[3],string)" "Film Dokumenter Nusantara" 5000000000000000000 '["Pra-Produksi","Produksi","Pasca-Produksi"]' '[2000000000000000000,2000000000000000000,1000000000000000000]' "ipfs://bafkreigfntvzwrl7q3bbtq2a3zxnpigycxt6z5m3tb6f36r7utmximlmeq" --rpc-url $env:RPC_URL --private-key $env:PRIVATE_KEY
```

## Load Env:
```bash
Get-Content .env | ForEach-Object {
    if ($_ -match "^(.*?)=(.*)$") {
        [Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
    }
}
```

## Verify Contract:
```bash
forge verify-contract --chain sepolia --compiler-version v0.8.20+commit.a1b79de6 --num-of-optimizations 200 --etherscan-api-key "$env:ETHERSCAN_API_KEY" <contract_addr> src/<file_name>:<class_name>
```
## Support Project:
```bash
cast send $env:FACTORY_ADDR "supportProject(uint256)" <project_id> --value <support_amount> --rpc-url $env:RPC_URL --private-key $env:PRIVATE_KEY
```
cast send $env:FACTORY_ADDR "supportProject(uint256)" 1 --value 500 --rpc-url $env:RPC_URL --private-key $env:PRIVATE_KEY


## Get Project Reward URI
```bash
cast call $env:FACTORY_ADDR "getProjectRewardURI(uint256)(string)" <project_id> --rpc-url $env:RPC_URL
```

forge verify-contract --chain sepolia --compiler-version v0.8.30+commit.31d8a9cf --num-of-optimizations 200 --etherscan-api-key $env:ETHERSCAN_API_KEY 0xA764B35ccb50773f5b1C6783e735311c404C2a83 src/RewardNFT.sol:RewardNFT
forge verify-contract --chain sepolia --compiler-version v0.8.30+commit.31d8a9cf --num-of-optimizations 200 --etherscan-api-key $env:ETHERSCAN_API_KEY 0xE2dBF05a47ad8a9A82C8624e77171bAe6aE6e3d5 src/ProjectFactory.sol:ProjectFactory
forge verify-contract --chain sepolia --compiler-version v0.8.30+commit.31d8a9cf --num-of-optimizations 200 --etherscan-api-key $env:ETHERSCAN_API_KEY 0x98220e68cb9B019c3E26B8F1e5e7C4bc973E534a src/ReputationManager.sol:ReputationManager