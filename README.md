## Cara Deploy ke Local Chain

- jalankan dulu anvil, tinggal ketik 'anvil' di terminal
- di terminal tsb, bakal muncul priv key. nah priv keynya kalian copas aja, masukin ke file .env
- misalnya: PRIVATE_KEY = "0xblablablablabla"
- tinggal jalankan command berikut:
 ```shell
forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

## Cara Deploy ke Public Chain (Sepolia Testnet)

- Buat file .env
```shell
PRIVATE_KEY=0x<ADDR>
RPC_URL=https://eth-sepolia.g.alchemy.com/v2/<API_KEY>
```
- Load .env di **terminal**:
```shell
Get-Content .env | ForEach-Object {
    if ($_ -match "^(.*?)=(.*)$") {
        [Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
    }
}
```
- Jalankan Script berikut:
```shell
forge script script/Deploy.s.sol --rpc-url $env:RPC_URL --private-key $env:PRIVATE_KEY --broadcast
```
- Nanti akan terlihat alamat deploy dari kontrak ProjectFactory, ReputationManager, serta RewardNFT. Masukkan alamat alamat tsb ke dalam .env
- Bentuk .env kurang lebih akan menjadi seperti ini:
```shell
PRIVATE_KEY=0x<ADDR>
RPC_URL=https://eth-sepolia.g.alchemy.com/v2/<API_KEY>

FACTORY_ADDR=0x<ADDR>
NFT_ADDR=0x<ADDR>
REPUTATION_ADDR=0x<ADDR>
```







## Foundry

**Foundry is a blazing fast, portable and modular toolkit for Ethereum application development written in Rust.**

Foundry consists of:
- **Forge**: Ethereum testing framework (like Truffle, Hardhat and DappTools).
- **Cast**: Swiss army knife for interacting with EVM smart contracts, sending transactions and getting chain data.
- **Anvil**: Local Ethereum node, akin to Ganache, Hardhat Network.
- **Chisel**: Fast, utilitarian, and verbose solidity REPL.

## Documentation

https://book.getfoundry.sh/

## Usage

### Build

```shell
$ forge build
```

### Test

```shell
$ forge test
```

### Format

```shell
$ forge fmt
```

### Gas Snapshots

```shell
$ forge snapshot
```

### Anvil

```shell
$ anvil
```

### Deploy

```shell
$ forge script script/Counter.s.sol:CounterScript --rpc-url <your_rpc_url> --private-key <your_private_key>
```

### Cast

```shell
$ cast <subcommand>
```

### Help

```shell
$ forge --help
$ anvil --help
$ cast --help
```
