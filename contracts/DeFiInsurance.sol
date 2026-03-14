// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

/**
 * @title DeFiInsurance
 * @dev 链上保险协议
 */
contract DeFiInsurance is Ownable {
    using Counters for Counters.Counter;

    // 保险类型
    enum CoverageType {
        SMART_CONTRACT_HACK,
        LIQUIDATION,
        STABLECOIN_DEPEG,
        EXCHANGE_HACK,
        BRIDGE_EXPLOIT
    }

    // 保单状态
    enum PolicyStatus {
        NONE,
        ACTIVE,
        EXPIRED,
        CLAIMED,
        CANCELLED
    }

    // 理赔状态
    enum ClaimStatus {
        NONE,
        PENDING,
        APPROVED,
        REJECTED,
        PAID
    }

    // 保单结构
    struct Policy {
        uint256 id;
        address insured;
        address protocol;
        CoverageType coverageType;
        uint256 coverageAmount;
        uint256 premium;
        uint256 startTime;
        uint256 endTime;
        PolicyStatus status;
        uint256 claimsCount;
    }

    // 理赔结构
    struct Claim {
        uint256 id;
        uint256 policyId;
        address claimant;
        uint256 amount;
        string evidence;
        ClaimStatus status;
        uint256 filedAt;
        uint256 processedAt;
    }

    // 状态变量
    mapping(uint256 => Policy) public policies;
    mapping(uint256 => Claim) public claims;
    mapping(address => uint256[]) public userPolicies;
    mapping(address => uint256) public protocolRiskScore;
    mapping(CoverageType => uint256) public baseRates;

    Counters.Counter private _policyId;
    Counters.Counter private _claimId;

    // 资金池
    address public pool;
    address public oracle;

    uint256 public constant MAX_COVERAGE = 1000 ether;
    uint256 public constant MIN_DURATION = 7 days;
    uint256 public constant MAX_DURATION = 365 days;

    // 事件
    event PolicyPurchased(
        uint256 indexed policyId,
        address indexed insured,
        address protocol,
        CoverageType coverageType,
        uint256 coverageAmount,
        uint256 premium
    );
    event PolicyExpired(uint256 indexed policyId);
    event PolicyCancelled(uint256 indexed policyId);
    event ClaimFiled(
        uint256 indexed claimId,
        uint256 indexed policyId,
        address indexed claimant,
        uint256 amount
    );
    event ClaimApproved(uint256 indexed claimId, uint256 amount);
    event ClaimRejected(uint256 indexed claimId, string reason);
    event ClaimPaid(uint256 indexed claimId, address indexed claimant, uint256 amount);

    constructor(address _pool, address _oracle) Ownable(msg.sender) {
        pool = _pool;
        oracle = _oracle;

        // 设置基础费率（基点）
        baseRates[CoverageType.SMART_CONTRACT_HACK] = 200;    // 2%
        baseRates[CoverageType.LIQUIDATION] = 150;            // 1.5%
        baseRates[CoverageType.STABLECOIN_DEPEG] = 100;      // 1%
        baseRates[CoverageType.EXCHANGE_HACK] = 300;         // 3%
        baseRates[CoverageType.BRIDGE_EXPLOIT] = 400;        // 4%
    }

    /**
     * @dev 购买保险
     */
    function purchasePolicy(
        address _protocol,
        CoverageType _type,
        uint256 _coverageAmount,
        uint256 _duration
    ) external payable returns (uint256) {
        require(_coverageAmount > 0 && _coverageAmount <= MAX_COVERAGE, "Invalid coverage");
        require(_duration >= MIN_DURATION && _duration <= MAX_DURATION, "Invalid duration");

        uint256 premium = calculatePremium(_protocol, _type, _coverageAmount, _duration);
        require(msg.value >= premium, "Insufficient premium");

        _policyId.increment();
        uint256 policyId = _policyId.current();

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

        userPolicies[msg.sender].push(policyId);

        // 转入资金池
        payable(pool).transfer(msg.value);

        emit PolicyPurchased(policyId, msg.sender, _protocol, _type, _coverageAmount, premium);

        return policyId;
    }

    /**
     * @dev 计算保费
     */
    function calculatePremium(
        address _protocol,
        CoverageType _type,
        uint256 _coverageAmount,
        uint256 _duration
    ) public view returns (uint256) {
        uint256 baseRate = baseRates[_type];
        uint256 riskMultiplier = protocolRiskScore[_protocol] > 0
            ? protocolRiskScore[_protocol]
            : 100; // 默认 1x

        uint256 annualPremium = (_coverageAmount * baseRate * riskMultiplier) / 10000;
        uint256 premium = (annualPremium * _duration) / 365 days;

        return premium;
    }

    /**
     * @dev 提交理赔
     */
    function fileClaim(
        uint256 _policyId,
        string calldata _evidence
    ) external returns (uint256) {
        Policy storage policy = policies[_policyId];

        require(policy.insured == msg.sender, "Not policy owner");
        require(policy.status == PolicyStatus.ACTIVE, "Policy not active");
        require(block.timestamp <= policy.endTime, "Policy expired");
        require(policy.claimsCount == 0, "Already claimed");

        _claimId.increment();
        uint256 claimId = _claimId.current();

        claims[claimId] = Claim({
            id: claimId,
            policyId: _policyId,
            claimant: msg.sender,
            amount: policy.coverageAmount,
            evidence: _evidence,
            status: ClaimStatus.PENDING,
            filedAt: block.timestamp,
            processedAt: 0
        });

        policy.claimsCount++;

        emit ClaimFiled(claimId, _policyId, msg.sender, policy.coverageAmount);

        return claimId;
    }

    /**
     * @dev 批准理赔（治理/预言机）
     */
    function approveClaim(uint256 _claimId, bytes calldata _oracleSignature) external {
        Claim storage claim = claims[_claimId];
        Policy storage policy = policies[claim.policyId];

        require(claim.status == ClaimStatus.PENDING, "Claim not pending");
        require(msg.sender == oracle || msg.sender == owner(), "Not authorized");

        // 验证预言机签名（简化）
        // 实际实现需要完整的签名验证

        claim.status = ClaimStatus.APPROVED;
        claim.processedAt = block.timestamp;
        policy.status = PolicyStatus.CLAIMED;

        emit ClaimApproved(_claimId, claim.amount);
    }

    /**
     * @dev 拒绝理赔
     */
    function rejectClaim(uint256 _claimId, string calldata _reason) external onlyOwner {
        Claim storage claim = claims[_claimId];

        require(claim.status == ClaimStatus.PENDING, "Claim not pending");

        claim.status = ClaimStatus.REJECTED;
        claim.processedAt = block.timestamp;

        emit ClaimRejected(_claimId, _reason);
    }

    /**
     * @dev 支付理赔
     */
    function payClaim(uint256 _claimId) external {
        Claim storage claim = claims[_claimId];

        require(claim.status == ClaimStatus.APPROVED, "Claim not approved");

        claim.status = ClaimStatus.PAID;

        // 从资金池支付
        (bool success, ) = payable(claim.claimant).call{value: claim.amount}("");
        require(success, "Payment failed");

        emit ClaimPaid(_claimId, claim.claimant, claim.amount);
    }

    /**
     * @dev 取消保单
     */
    function cancelPolicy(uint256 _policyId) external {
        Policy storage policy = policies[_policyId];

        require(policy.insured == msg.sender, "Not policy owner");
        require(policy.status == PolicyStatus.ACTIVE, "Policy not active");

        policy.status = PolicyStatus.CANCELLED;

        emit PolicyCancelled(_policyId);
    }

    /**
     * @dev 获取用户保单
     */
    function getUserPolicies(address _user) external view returns (uint256[] memory) {
        return userPolicies[_user];
    }

    /**
     * @dev 获取保单详情
     */
    function getPolicy(uint256 _policyId) external view returns (Policy memory) {
        return policies[_policyId];
    }

    /**
     * @dev 获取理赔详情
     */
    function getClaim(uint256 _claimId) external view returns (Claim memory) {
        return claims[_claimId];
    }

    // 管理函数
    function setProtocolRiskScore(address _protocol, uint256 _score) external onlyOwner {
        protocolRiskScore[_protocol] = _score;
    }

    function setBaseRate(CoverageType _type, uint256 _rate) external onlyOwner {
        baseRates[_type] = _rate;
    }

    function setPool(address _pool) external onlyOwner {
        pool = _pool;
    }

    function setOracle(address _oracle) external onlyOwner {
        oracle = _oracle;
    }

    receive() external payable {}
}
