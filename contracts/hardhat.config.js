require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();

const FHENIX_RPC = "https://api.nitrogen.fhenix.zone";
const PRIVATE_KEY = process.env.DEPLOYER_PRIVATE_KEY || "";

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: {
    version: "0.8.26",
    settings: {
      optimizer: { enabled: true, runs: 200 },
      evmVersion: "cancun",
    },
  },
  networks: {
    fhenix_nitrogen: {
      url: FHENIX_RPC,
      chainId: 8008135,
      accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
      gasPrice: "auto",
    },
  },
};