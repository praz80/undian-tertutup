import { ethers, fhevm } from "hardhat";
import { expect } from "chai";

describe("UndianTertutup", function () {
  it("full sealed-draw flow: encrypted pick -> encrypted draw -> owner-only result", async function () {
    if (!fhevm.isMock) this.skip();
    const [deployer, alice, bob] = await ethers.getSigners();
    const factory = await ethers.getContractFactory("UndianTertutup");
    const game: any = await factory.deploy();
    const addr = await game.getAddress();

    // Alice picks 7 (encrypted), Bob picks 99 (out of range -> clamped, never wins)
    for (const [signer, pick] of [[alice, 7], [bob, 99]] as const) {
      const enc = await fhevm.createEncryptedInput(addr, signer.address).add8(pick).encrypt();
      const tx = await game.connect(signer).joinRound(enc.handles[0], enc.inputProof);
      await tx.wait();
    }
    expect(await game.playerCount(1)).to.eq(2n);
    // result handle is zero before close
    expect(await game.myResult(1, alice.address)).to.eq(ethers.ZeroHash);

    // double-join rejected
    const enc2 = await fhevm.createEncryptedInput(addr, alice.address).add8(3).encrypt();
    await expect(game.connect(alice).joinRound(enc2.handles[0], enc2.inputProof)).to.be.revertedWith("already played");

    const closeTx = await game.connect(deployer).closeRound();
    await closeTx.wait();
    expect(await game.isClosed(1)).to.eq(true);
    expect(await game.currentRound()).to.eq(2n);

    // Bob (clamped pick) must lose; Alice decrypts only her own result
    const bobHandle = await game.myResult(1, bob.address);
    const bobWon = await fhevm.userDecryptEbool(bobHandle, addr, bob);
    expect(bobWon).to.eq(false);

    const aliceHandle = await game.myResult(1, alice.address);
    const aliceWon = await fhevm.userDecryptEbool(aliceHandle, addr, alice);
    expect(typeof aliceWon).to.eq("boolean");
    console.log(`Alice picked 7, sealed draw result: won=${aliceWon}`);

    // Alice cannot decrypt Bob's result (no ACL permission)
    let denied = false;
    try {
      await fhevm.userDecryptEbool(bobHandle, addr, alice);
    } catch {
      denied = true;
    }
    expect(denied).to.eq(true);
  });
});
