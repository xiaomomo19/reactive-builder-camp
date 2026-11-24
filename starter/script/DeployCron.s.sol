// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { CronReactive } from "../src/CronReactive.sol";
import { CronCallback } from "../src/CronCallback.sol";

/// 定时小实验 · 第 1 步：Lasna 部署 CronReactive（带 lREACT 预付款）
///   forge script script/DeployCron.s.sol:DeployCronReactive --rpc-url $LASNA_RPC_URL --broadcast
contract DeployCronReactive is Script {
    function run() external {
        uint256 destChain = vm.envUint("DEST_CHAIN_ID");
        // Cron10 ≈ 每 10 秒一个 tick；想更慢可用 Cron100（约 2 分钟），topic 见 docs/cheatsheet.md 第 5 节
        uint256 cronTopic = vm.envOr(
            "CRON_TOPIC", uint256(0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687)
        );
        uint256 limit = vm.envOr("CRON_LIMIT", uint256(3)); // 最多执行 N 次后自动退订
        uint256 fund = vm.envOr("REACTIVE_FUND", uint256(0.4 ether)); // lREACT

        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));
        CronReactive r = new CronReactive{ value: fund }(destChain, cronTopic, limit);
        vm.stopBroadcast();

        console.log("CRON_REACTIVE_ADDR=", address(r));
        console.log("cronTopic=", cronTopic);
        console.log("limit=", limit);
    }
}

/// 定时小实验 · 第 2 步：目标链（Sepolia）部署回调合约（带 ETH 付回调 gas）
///   forge script script/DeployCron.s.sol:DeployCronCallback --rpc-url $SEPOLIA_RPC_URL --broadcast
contract DeployCronCallback is Script {
    function run() external {
        address proxy = vm.envAddress("CALLBACK_PROXY");
        address reactive = vm.envAddress("CRON_REACTIVE_ADDR");
        uint256 fund = vm.envOr("CALLBACK_FUND", uint256(0.02 ether));

        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));
        CronCallback c = new CronCallback{ value: fund }(IPayable(payable(proxy)), reactive);
        vm.stopBroadcast();

        console.log("CRON_CALLBACK_ADDR=", address(c));
    }
}

/// 定时小实验 · 第 3 步：回 Lasna 把回调地址绑定给 CronReactive
///   forge script script/DeployCron.s.sol:SetCronRecipient --rpc-url $LASNA_RPC_URL --broadcast
contract SetCronRecipient is Script {
    function run() external {
        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));
        CronReactive(payable(vm.envAddress("CRON_REACTIVE_ADDR"))).setRecipient(vm.envAddress("CRON_CALLBACK_ADDR"));
        vm.stopBroadcast();
        console.log("recipient set; cron will start firing on next tick");
    }
}
