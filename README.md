# DeFi Insurance

> 🛡️ 链上保险协议

**Decentralized Insurance for DeFi Risks**

## 为什么需要 DeFi Insurance？

- 智能合约漏洞频发
- 清算风险无保障
- 中心化保险昂贵
- 理赔流程不透明

## 功能特性

- ✅ **智能合约保险** - 漏洞/攻击保障
- ✅ **清算保护** - 价格暴跌保护
- ✅ **资金池模式** - DAO 治理
- ✅ **自动理赔** - 预言机触发
- ✅ **风险评估** - AI 评分
- ✅ **再保险** - 分散风险

## 快速开始

### 部署合约

```bash
npm install
npm run compile
npm run deploy
```

### 购买保险

```javascript
await insurance.purchasePolicy(
    protocolAddress,   // 要保险的协议
    coverageType,      // 保险类型
    coverageAmount,    // 保险金额
    duration,          // 时长（秒）
    { value: premium }
);
```

### 理赔

```javascript
await insurance.claim(
    policyId,
    proofOfLoss,
    oracleSignature
);
```

## 架构

```
┌─────────────┐
│   用户端    │
└──────┬──────┘
       │
       ▼
┌──────────────────┐      ┌──────────────┐
│   Insurance Pool │─────▶│   Treasury   │
│   (保险池)       │      │   (资金库)   │
└────────┬─────────┘      └──────────────┘
         │
         ├──────────────┐
         ▼              ▼
┌─────────────┐  ┌─────────────┐
│  Chainlink  │  │  Risk DAO   │
│  Oracle     │  │  (治理)     │
└─────────────┘  └─────────────┘
```

## 合约架构

```
contracts/
├── DeFiInsurance.sol     # 主合约
├── InsurancePool.sol     # 资金池
├── ClaimsManager.sol     # 理赔管理
└── RiskAssessment.sol    # 风险评估
```

## 核心功能

### 1. 保险类型

```solidity
enum CoverageType {
    SMART_CONTRACT_HACK,   // 合约漏洞
    LIQUIDATION,           // 清算保护
    STABLECOIN_DEPEG,     // 稳定币脱锚
    EXCHANGE_HACK,         // 交易所被盗
    BRIDGE_EXPLOIT         // 跨链桥漏洞
}
```

### 2. 购买保险

```solidity
function purchasePolicy(
    address _protocol,
    CoverageType _type,
    uint256 _coverageAmount,
    uint256 _duration
) external payable returns (uint256 policyId) {
    // 计算保费
    uint256 premium = calculatePremium(_protocol, _type, _coverageAmount, _duration);
    require(msg.value >= premium, "Insufficient premium");

    // 创建保单
    policyId = ++policyCounter;
    policies[policyId] = Policy({
        id: policyId,
        insured: msg.sender,
        protocol: _protocol,
        coverageType: _type,
        coverageAmount: _coverageAmount,
        premium: premium,
        startTime: block.timestamp,
        endTime: block.timestamp + _duration,
        status: PolicyStatus.ACTIVE,
        claimsCount: 0
    });

    // 存入资金池
    pool.deposit{value: msg.value}();

    emit PolicyPurchased(policyId, msg.sender, _protocol, _coverageAmount);
}
```

### 3. 理赔流程

```solidity
function fileClaim(
    uint256 _policyId,
    bytes calldata _evidence,
    bytes calldata _oracleData
) external returns (uint256 claimId) {
    Policy storage policy = policies[_policyId];
    
    require(policy.insured == msg.sender, "Not policy owner");
    require(policy.status == PolicyStatus.ACTIVE, "Policy not active");
    require(block.timestamp <= policy.endTime, "Policy expired");

    // 验证 Oracle 数据
    require(verifyOracle(_oracleData), "Invalid oracle data");

    // 创建理赔
    claimId = ++claimCounter;
    claims[claimId] = Claim({
        id: claimId,
        policyId: _policyId,
        claimant: msg.sender,
        amount: policy.coverageAmount,
        evidence: _evidence,
        status: ClaimStatus.PENDING,
        filedAt: block.timestamp
    });

    emit ClaimFiled(claimId, _policyId, msg.sender, policy.coverageAmount);
}
```

### 4. 自动理赔（预言机触发）

```solidity
function autoPayClaim(
    uint256 _claimId,
    bytes calldata _oracleSignature
) external {
    Claim storage claim = claims[_claimId];
    Policy storage policy = policies[claim.policyId];

    // 验证预言机签名
    require(
        verifyOracleSignature(_claimId, _oracleSignature),
        "Invalid oracle signature"
    );

    // 更新状态
    claim.status = ClaimStatus.APPROVED;
    policy.status = PolicyStatus.CLAIMED;

    // 支付理赔
    uint256 payout = claim.amount;
    pool.withdraw(claim.claimant, payout);

    emit ClaimPaid(_claimId, claim.claimant, payout);
}
```

## 保费计算

```solidity
function calculatePremium(
    address _protocol,
    CoverageType _type,
    uint256 _coverageAmount,
    uint256 _duration
) public view returns (uint256) {
    // 基础费率（年化）
    uint256 baseRate = riskAssessment.getRiskScore(_protocol, _type);

    // 按比例计算
    uint256 annualPremium = (_coverageAmount * baseRate) / 10000;
    
    // 按时长调整
    uint256 premium = (annualPremium * _duration) / 365 days;

    return premium;
}
```

## 风险评分

| 风险等级 | 评分 | 费率（年化） |
|---------|------|-------------|
| 低风险 | 0-30 | 1% |
| 中风险 | 31-60 | 2.5% |
| 高风险 | 61-80 | 5% |
| 极高风险 | 81-100 | 10% |

## 资金池机制

### 流动性提供者 (LP)

```solidity
function provideLiquidity() external payable {
    pool.deposit{value: msg.value}();
    
    // 铸造 LP 代币
    uint256 shares = calculateShares(msg.value);
    _mint(msg.sender, shares);
}
```

### 收益分配

- 80% - LP 提供者
- 10% - DAO 金库
- 5% - 风险评估者
- 5% - 协议费用

## 前端功能

- 🛡️ 购买保险
- 📋 保单管理
- 💰 理赔申请
- 📊 风险评分
- 💸 流动性挖矿

## 技术栈

- **合约**: Solidity + Hardhat
- **预言机**: Chainlink + Band Protocol
- **前端**: Next.js + wagmi
- **治理**: Snapshot + Gnosis Safe

## 黑客松信息

- **赛道**: DeFi / Risk
- **创新点**: 自动理赔 + DAO 风险评估
- **演示**: 购买保险 → 触发事件 → 自动理赔

## 安全机制

- ✅ 多签治理
- ✅ 预言机验证
- ✅ 资金池上限
- ✅ 紧急暂停
- ✅ 审计

## License

MIT
