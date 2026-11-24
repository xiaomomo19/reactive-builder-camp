// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { CronReactive } from "../src/CronReactive.sol";
import { CronCallback } from "../src/CronCallback.sol";

/// @dev 本地模拟 Lasna 的系统合约（0x8888…）：记录订阅/退订，把回调请求存起来
contract CronMockSystem {
    struct Sub { uint256 chainId; address contract_; uint256 topic0; }
    Sub[] public subs;
    uint256 public unsubscribeCount;
    ISystemContract.CallbackConfiguration_V_1_0[] public requests;

    function subscribe(uint256 c, address a, uint256 t0, uint256, uint256, uint256) external { subs.push(Sub(c, a, t0)); }
    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external { unsubscribeCount++; }
    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory cfg) external { requests.push(cfg); }
    function debt(address) external pure returns (uint256) { return 0; }
    function requestCount() external view returns (uint256) { return requests.length; }
    function lastRequest() external view returns (ISystemContract.CallbackConfiguration_V_1_0 memory) { return requests[requests.length - 1]; }
    receive() external payable {}
}

/// @dev 本地模拟目标链 Callback Proxy：把 payload 第一个 address 参数替换成 reactive 地址再调用
contract CronMockProxy {
    function debt(address) external pure returns (uint256) { return 0; }
    receive() external payable {}
    function deliver(address recipient, address reactive, bytes memory payload) external returns (bool ok, bytes memory ret) {
        assembly { mstore(add(payload, 36), reactive) }
        (ok, ret) = recipient.call(payload);
    }
}

contract CronTest is Test {
    uint256 constant DEST_CHAIN = 11155111;
    uint256 constant CRON_TOPIC = 0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687;
    address constant CRON_SOURCE = 0x0000000000000000000000000000000000fffFfF;
    uint256 constant LIMIT = 3;

    CronMockSystem system;
    CronMockProxy proxy;
    CronReactive reactive;
    CronCallback callback;

    function setUp() public {
        CronMockSystem impl = new CronMockSystem();
        vm.etch(0x8888888888888888888888888888888888888888, address(impl).code);
        system = CronMockSystem(payable(0x8888888888888888888888888888888888888888));
        proxy = new CronMockProxy();
        reactive = new CronReactive{ value: 1 ether }(DEST_CHAIN, CRON_TOPIC, LIMIT);
        callback = new CronCallback{ value: 0.1 ether }(IPayable(payable(address(proxy))), address(reactive));
        reactive.setRecipient(address(callback));
    }

    /// @dev 伪造一条 Cron 事件：来自系统地址、topic0 是 Cron，data 是触发块号（未被使用）
    function _cronLog() internal view returns (IReactive.LogRecord memory l) {
        l.chainId = block.chainid;
        l.contractAddress = CRON_SOURCE;
        l.topic0 = CRON_TOPIC;
        l.data = abi.encode(block.number);
        l.opCode = 2;
    }

    function test_subscribedToCronInConstructor() public view {
        (uint256 c, address a, uint256 t0) = system.subs(0);
        assertEq(c, block.chainid);
        assertEq(a, reactive.CRON_SOURCE());
        assertEq(t0, CRON_TOPIC);
    }

    function test_reactOnlySystem() public {
        vm.expectRevert();
        reactive.react(_cronLog());
    }

    function test_tickTriggersCallbackWithTimestamp() public {
        vm.prank(address(system));
        reactive.react(_cronLog());
        assertEq(system.requestCount(), 1);
        ISystemContract.CallbackConfiguration_V_1_0 memory r = system.lastRequest();
        assertEq(r.chainId, DEST_CHAIN);
        assertEq(r.recipient, address(callback));

        (bool ok,) = proxy.deliver(address(callback), address(reactive), r.payload);
        assertTrue(ok);
        assertEq(callback.count(), 1);
        assertEq(callback.lastTick(), 1);
        assertGt(callback.lastTimestamp(), 0); // 目标链时间戳已记录
    }

    function test_stopsAfterLimit() public {
        vm.startPrank(address(system));
        reactive.react(_cronLog()); // 1
        reactive.react(_cronLog()); // 2
        reactive.react(_cronLog()); // 3 → 归零、退订
        reactive.react(_cronLog()); // 第 4 次：stopped，直接 return
        vm.stopPrank();
        assertEq(system.requestCount(), LIMIT);
        assertEq(system.unsubscribeCount(), 1);
        assertEq(reactive.remaining(), 0);
        assertTrue(reactive.stopped());
        assertEq(reactive.tickCount(), LIMIT);
    }

    function test_noRecipientNoCount() public {
        // 新建一个没绑定 recipient 的合约
        CronReactive r2 = new CronReactive{ value: 1 ether }(DEST_CHAIN, CRON_TOPIC, LIMIT);
        vm.prank(address(system));
        r2.react(_cronLog());
        assertEq(r2.remaining(), LIMIT);
        assertEq(system.requestCount(), 0);
    }

    function test_callbackRejectsDirectCall() public {
        bytes memory payload = abi.encodeWithSignature("onTick(address,uint256)", address(reactive), 1);
        (bool ok,) = address(callback).call(payload); // msg.sender 不是 proxy
        assertFalse(ok);
        assertEq(callback.count(), 0);
    }
}
