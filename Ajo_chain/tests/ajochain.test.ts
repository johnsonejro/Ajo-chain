
import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

// Test accounts
const address1 = 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5';
const address2 = 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG';
const deployer = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM';

const contractName = "ajochain";

describe("AjoChain Contract Tests", () => {
  beforeEach(() => {
    // Reset simnet state before each test
  });

  it("ensures simnet is well initialised", () => {
    expect(simnet.blockHeight).toBeDefined();
  });

  it("should create a new group successfully", () => {
    const { result } = simnet.callPublicFn(
      contractName,
      "create-group",
      [Cl.uint(1000), Cl.uint(5)],
      address1
    );
    
    expect(result).toBeOk(Cl.uint(1));
  });

  it("should reject group creation with invalid parameters", () => {
    // Test with zero contribution amount
    const { result } = simnet.callPublicFn(
      contractName,
      "create-group",
      [Cl.uint(0), Cl.uint(5)],
      address1
    );
    
    expect(result).toBeErr(Cl.uint(103)); // ERR-INVALID-AMOUNT
  });

  it("should allow users to join a group", () => {
    // First create a group
    simnet.callPublicFn(
      contractName,
      "create-group",
      [Cl.uint(1000), Cl.uint(5)],
      address1
    );

    // Then join the group
    const { result } = simnet.callPublicFn(
      contractName,
      "join-group",
      [Cl.uint(1)],
      address2
    );
    
    expect(result).toBeOk(Cl.bool(true));
  });

  it("should prevent joining the same group twice", () => {
    // Create and join a group
    simnet.callPublicFn(
      contractName,
      "create-group",
      [Cl.uint(1000), Cl.uint(5)],
      address1
    );
    
    simnet.callPublicFn(
      contractName,
      "join-group",
      [Cl.uint(1)],
      address2
    );

    // Try to join again
    const { result } = simnet.callPublicFn(
      contractName,
      "join-group",
      [Cl.uint(1)],
      address2
    );
    
    expect(result).toBeErr(Cl.uint(105)); // ERR-ALREADY-MEMBER
  });

  it("should return correct group information", () => {
    // Create a group
    simnet.callPublicFn(
      contractName,
      "create-group",
      [Cl.uint(1000), Cl.uint(5)],
      address1
    );

    // Get group info
    const { result } = simnet.callReadOnlyFn(
      contractName,
      "get-group-info",
      [Cl.uint(1)],
      address1
    );
    
    expect(result).toBeSome(Cl.tuple({
      "creator": Cl.principal(address1),
      "contribution-amount": Cl.uint(1000),
      "max-members": Cl.uint(5),
      "current-members": Cl.uint(0),
      "total-pool": Cl.uint(0),
      "current-round": Cl.uint(1),
      "status": Cl.uint(0),
      "created-at": Cl.uint(simnet.blockHeight),
      "round-start-block": Cl.uint(0),
      "total-rounds": Cl.uint(5),
    }));
  });

  it("should return contract statistics", () => {
    const { result } = simnet.callReadOnlyFn(
      contractName,
      "get-contract-stats",
      [],
      address1
    );
    
    expect(result).toBeTuple({
      "total-groups": Cl.uint(0),
      "contract-fee-rate": Cl.uint(50),
      "max-group-size": Cl.uint(50),
      "min-group-size": Cl.uint(3),
      "blocks-per-week": Cl.uint(1008),
      "contribution-window": Cl.uint(144),
    });
  });

  it("should prevent non-owner from updating fee rate", () => {
    const { result } = simnet.callPublicFn(
      contractName,
      "update-fee-rate",
      [Cl.uint(100)],
      address1
    );
    
    expect(result).toBeErr(Cl.uint(100)); // ERR-NOT-AUTHORIZED
  });

  it("should allow owner to update fee rate", () => {
    const { result } = simnet.callPublicFn(
      contractName,
      "update-fee-rate",
      [Cl.uint(100)],
      deployer
    );
    
    expect(result).toBeOk(Cl.bool(true));
  });
});
