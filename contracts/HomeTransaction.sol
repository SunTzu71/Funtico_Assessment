pragma solidity >=0.8.0 <0.9.0;

contract HomeTransaction {
    // Constants
    uint constant timeBetweenDepositAndFinalization = 5 minutes;
    uint constant depositPercentage = 10;

    enum ContractState {
        WaitingSellerSignature,
        WaitingBuyerSignature,
        WaitingRealtorReview,
        WaitingFinalization,
        Finalized,
        Rejected }
    ContractState public contractState = ContractState.WaitingSellerSignature;

    // SECURITY FIX #1: Added reentrancy guard to prevent reentrancy attacks
    bool private locked;

    // Roles acting on contract
    address payable public realtor;
    address payable public seller;
    address payable public buyer;

    // Contract details
    string public homeAddress;
    string public zip;
    string public city;
    uint public realtorFee;
    uint public price;

    // Set when buyer signs and pays deposit
    uint public deposit;
    uint public finalizeDeadline;

    // Set when realtor reviews closing conditions
    enum ClosingConditionsReview { Pending, Accepted, Rejected }
    ClosingConditionsReview public closingConditionsReview = ClosingConditionsReview.Pending;

    // SECURITY FIX #7: Added events for tracking critical state changes (was missing)
    event SellerSigned(address indexed seller);
    event BuyerSigned(address indexed buyer, uint deposit);
    event RealtorReviewed(address indexed realtor, bool accepted);
    event TransactionFinalized(address indexed buyer, uint price);
    event TransactionWithdrawn(address indexed initiator);
    event DepositRefunded(address indexed buyer, uint amount);

    // SECURITY FIX #1: Reentrancy protection modifier
    modifier noReentrancy() {
        require(!locked, "No reentrancy allowed");
        locked = true;
        _;
        locked = false;
    }

    constructor(
        string memory _address,
        string memory _zip,
        string memory _city,
        uint _realtorFee,
        uint _price,
        address payable _realtor,
        address payable _seller,
        address payable _buyer) {
        require(_price >= _realtorFee, "Price needs to be more than realtor fee!");
        // SECURITY FIX: Added address validation to prevent zero addresses
        require(_realtor != address(0), "Invalid realtor address");
        require(_seller != address(0), "Invalid seller address");
        require(_buyer != address(0), "Invalid buyer address");

        realtor = _realtor;
        seller = _seller;
        buyer = _buyer;
        homeAddress = _address;
        zip = _zip;
        city = _city;
        price = _price;
        realtorFee = _realtorFee;
    }

    function sellerSignContract() public {
        require(seller == msg.sender, "Only seller can sign contract");
        require(contractState == ContractState.WaitingSellerSignature, "Wrong contract state");

        contractState = ContractState.WaitingBuyerSignature;

        emit SellerSigned(msg.sender);
    }

    function buyerSignContractAndPayDeposit() public payable {
        require(buyer == msg.sender, "Only buyer can sign contract");
        require(contractState == ContractState.WaitingBuyerSignature, "Wrong contract state");
        require(msg.value >= price * depositPercentage / 100 && msg.value <= price, "Buyer needs to deposit between 10% and 100% to sign contract");

        // SECURITY FIX #6: Replaced deprecated 'now' with 'block.timestamp'
        deposit = msg.value;
        finalizeDeadline = block.timestamp + timeBetweenDepositAndFinalization;
        contractState = ContractState.WaitingRealtorReview;

        emit BuyerSigned(msg.sender, deposit);
    }

    // SECURITY FIX #1: Added noReentrancy modifier to prevent reentrancy attack
    function realtorReviewedClosingConditions(bool accepted) public noReentrancy {
        require(realtor == msg.sender, "Only realtor can review closing conditions");
        require(contractState == ContractState.WaitingRealtorReview, "Wrong contract state");

        if (accepted) {
            closingConditionsReview = ClosingConditionsReview.Accepted;
            contractState = ContractState.WaitingFinalization;
        } else {
            closingConditionsReview = ClosingConditionsReview.Rejected;
            // SECURITY FIX #2: Update state BEFORE external call (Checks-Effects-Interactions)
            contractState = ContractState.Rejected;

            // SECURITY FIX #2: Store amount and reset deposit before transfer
            uint refundAmount = deposit;
            deposit = 0;

            // SECURITY FIX #5: Replace .transfer() with .call{value}() for safer transfer
            (bool success, ) = buyer.call{value: refundAmount}("");
            require(success, "Refund transfer failed");

            emit DepositRefunded(buyer, refundAmount);
        }

        emit RealtorReviewed(msg.sender, accepted);
    }

    // SECURITY FIX #1: Added noReentrancy modifier to prevent reentrancy attack
    function buyerFinalizeTransaction() public payable noReentrancy {
        require(buyer == msg.sender, "Only buyer can finalize transaction");
        require(contractState == ContractState.WaitingFinalization, "Wrong contract state");
        require(msg.value + deposit == price, "Buyer needs to pay the rest of the cost to finalize transaction");

        // SECURITY FIX #2: Update state BEFORE external calls (Checks-Effects-Interactions pattern)
        contractState = ContractState.Finalized;
        uint sellerAmount = price - realtorFee;
        uint realtorAmount = realtorFee;

        // SECURITY FIX #5: Replace .transfer() with .call{value}() for safer transfer
        (bool successSeller, ) = seller.call{value: sellerAmount}("");
        require(successSeller, "Seller transfer failed");

        (bool successRealtor, ) = realtor.call{value: realtorAmount}("");
        require(successRealtor, "Realtor transfer failed");

        emit TransactionFinalized(msg.sender, price);
    }

    // SECURITY FIX #3: Split function - buyer can withdraw anytime during WaitingFinalization
    // SECURITY FIX #1: Added noReentrancy modifier to prevent reentrancy attack
    function buyerWithdrawFromTransaction() public noReentrancy {
        require(buyer == msg.sender, "Only buyer can withdraw");
        require(contractState == ContractState.WaitingFinalization, "Wrong contract state");

        // SECURITY FIX #2: Update state BEFORE external calls
        contractState = ContractState.Rejected;

        // SECURITY FIX #4: Explicit check for underflow (also covered by Solidity 0.8+ automatic checks)
        require(deposit >= realtorFee, "Insufficient deposit for realtor fee");

        uint sellerAmount = deposit - realtorFee;
        uint realtorAmount = realtorFee;
        deposit = 0;

        // SECURITY FIX #5: Replace .transfer() with .call{value}() for safer transfer
        (bool successSeller, ) = seller.call{value: sellerAmount}("");
        require(successSeller, "Seller transfer failed");

        (bool successRealtor, ) = realtor.call{value: realtorAmount}("");
        require(successRealtor, "Realtor transfer failed");

        emit TransactionWithdrawn(msg.sender);
    }

    // SECURITY FIX #3: Split function - seller can only withdraw after deadline expires
    // SECURITY FIX #1: Added noReentrancy modifier to prevent reentrancy attack
    function sellerWithdrawFromTransaction() public noReentrancy {
        require(seller == msg.sender, "Only seller can withdraw");
        require(contractState == ContractState.WaitingFinalization, "Wrong contract state");
        // SECURITY FIX #6: Replaced deprecated 'now' with 'block.timestamp'
        require(block.timestamp >= finalizeDeadline, "Cannot withdraw before deadline");

        // SECURITY FIX #2: Update state BEFORE external calls
        contractState = ContractState.Rejected;

        // SECURITY FIX #4: Explicit check for underflow (also covered by Solidity 0.8+ automatic checks)
        require(deposit >= realtorFee, "Insufficient deposit for realtor fee");

        uint sellerAmount = deposit - realtorFee;
        uint realtorAmount = realtorFee;
        deposit = 0;

        // SECURITY FIX #5: Replace .transfer() with .call{value}() for safer transfer
        (bool successSeller, ) = seller.call{value: sellerAmount}("");
        require(successSeller, "Seller transfer failed");

        (bool successRealtor, ) = realtor.call{value: realtorAmount}("");
        require(successRealtor, "Realtor transfer failed");

        emit TransactionWithdrawn(msg.sender);
    }

    // View function to check contract balance
    function getContractBalance() public view returns (uint) {
        return address(this).balance;
    }
}
