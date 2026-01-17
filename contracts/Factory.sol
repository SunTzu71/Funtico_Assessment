pragma solidity >=0.8.0 <0.9.0;

import "./HomeTransaction.sol";

contract Factory {
  HomeTransaction[] contracts;

  // SECURITY FIX #7: Added event for tracking contract creation
  event ContractCreated(address indexed contractAddress, address indexed seller, address indexed buyer, uint price);

  function create(
        string memory _address,
        string memory _zip,
        string memory _city,
        uint _realtorFee,
        uint _price,
        address payable _seller,
        address payable _buyer) public returns(HomeTransaction homeTransaction)  {

    // SECURITY FIX: Added input validation to prevent invalid addresses
    require(_seller != address(0), "Invalid seller address");
    require(_buyer != address(0), "Invalid buyer address");
    require(_price > 0, "Price must be greater than 0");

    homeTransaction = new HomeTransaction(
      _address,
      _zip,
      _city,
      _realtorFee,
      _price,
      msg.sender,
      _seller,
      _buyer);

    contracts.push(homeTransaction);

    // SECURITY FIX #7: Emit event for off-chain tracking
    emit ContractCreated(address(homeTransaction), _seller, _buyer, _price);
  }

  function getInstance(uint index) public view returns (HomeTransaction instance) {
    require(index < contracts.length, "index out of range");

    instance = contracts[index];
  }

  function getInstances() public view returns (HomeTransaction[] memory instances) {
    instances = contracts;
  }

  function getInstanceCount() public view returns (uint count) {
    count = contracts.length;
  }
}
