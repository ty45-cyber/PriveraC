const hre = require("hardhat");
const fs = require("fs");

async function main() {
  const [deployer] = await hre.ethers.getSigners();

  console.log("Deploying Privara contracts on Fhenix Nitrogen");
  console.log("Deployer:", deployer.address);

  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("Balance:", hre.ethers.formatEther(balance), "tFHE");

  // Deploy Payroll contract
  const Payroll = await hre.ethers.getContractFactory("PrivaraPayroll");
  const payroll = await Payroll.deploy();
  await payroll.waitForDeployment();
  console.log("PrivaraPayroll deployed to:", await payroll.getAddress());

  // Deploy Governance contract
  const Governance = await hre.ethers.getContractFactory("PrivaraGovernance");
  const governance = await Governance.deploy();
  await governance.waitForDeployment();
  console.log("PrivaraGovernance deployed to:", await governance.getAddress());

  // Write addresses to file for Rust backend + frontend to consume
  const addresses = {
    payroll: await payroll.getAddress(),
    governance: await governance.getAddress(),
    network: "fhenix_nitrogen",
    chainId: 8008135,
    rpc: "https://api.nitrogen.fhenix.zone",
    explorer: "https://explorer.nitrogen.fhenix.zone",
    deployedAt: new Date().toISOString(),
  };

  fs.writeFileSync(
    "../deployed_addresses.json",
    JSON.stringify(addresses, null, 2)
  );

  console.log("\nDeployment complete. Addresses saved to deployed_addresses.json");
  console.log("Explorer:", `https://explorer.nitrogen.fhenix.zone/address/${await payroll.getAddress()}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});