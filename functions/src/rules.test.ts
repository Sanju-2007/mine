import {
  initializeTestEnvironment,
  RulesTestEnvironment,
  assertFails,
  assertSucceeds
} from "@firebase/rules-unit-testing";
import * as fs from "fs";
import * as path from "path";
import { doc, getDoc, setDoc, collectionGroup, query, where, getDocs } from "firebase/firestore";

describe("Firestore Security Rules", () => {
  let testEnv: RulesTestEnvironment;

  before(async () => {
    const rulesPath = path.resolve(__dirname, "../../firestore.rules");
    const rulesContent = fs.readFileSync(rulesPath, "utf8");

    testEnv = await initializeTestEnvironment({
      projectId: "aura-rules-test-project",
      firestore: {
        rules: rulesContent,
        host: "127.0.0.1",
        port: 8080
      }
    });
  });

  after(async () => {
    await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  it("should allow authenticated users to read profiles, but only the owner can write", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    const bobDb = testEnv.authenticatedContext("bob").firestore();

    // Alice can read Bob's profile
    await assertSucceeds(getDoc(doc(aliceDb, "users/bob")));

    // Alice cannot write Bob's profile
    await assertFails(setDoc(doc(aliceDb, "users/bob"), { name: "Bob New Name" }));

    // Bob can write his own profile
    await assertSucceeds(setDoc(doc(bobDb, "users/bob"), { name: "Bob" }));
  });

  it("should deny client writes containing phoneNumber or email on the public user document", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    
    // Alice tries to write public profile with phoneNumber
    await assertFails(
      setDoc(doc(aliceDb, "users/alice"), { name: "Alice", phoneNumber: "+15550100" })
    );

    // Alice tries to write public profile with email
    await assertFails(
      setDoc(doc(aliceDb, "users/alice"), { name: "Alice", email: "alice@example.com" })
    );

    // Alice can write phone/email to private subcollection
    await assertSucceeds(
      setDoc(doc(aliceDb, "users/alice/private/info"), { phoneNumber: "+15550100", email: "alice@example.com" })
    );
  });

  it("should deny clients from creating rooms directly", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      setDoc(doc(aliceDb, "rooms/room1"), { name: "Secret Room", creatorId: "alice" })
    );
  });

  it("should deny clients from modifying members directly", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      setDoc(doc(aliceDb, "rooms/room1/members/alice"), { role: "owner" })
    );
  });

  it("should restrict messages and SOS reads to members of the room only", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    const bobDb = testEnv.authenticatedContext("bob").firestore();

    // Insert room and member bypassed via admin context
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms/room1/members/alice"), { uid: "alice", role: "member" });
      await setDoc(doc(db, "rooms/room1/messages/msg1"), { text: "hello", senderId: "alice" });
      await setDoc(doc(db, "rooms/room1/sosEvents/sos1"), { senderId: "alice", resolved: false });
    });

    // Alice (member) can read
    await assertSucceeds(getDoc(doc(aliceDb, "rooms/room1/messages/msg1")));
    await assertSucceeds(getDoc(doc(aliceDb, "rooms/room1/sosEvents/sos1")));

    // Bob (non-member) cannot read
    await assertFails(getDoc(doc(bobDb, "rooms/room1/messages/msg1")));
    await assertFails(getDoc(doc(bobDb, "rooms/room1/sosEvents/sos1")));
  });

  it("should deny client creation of invitations in another user's mailbox directly", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    
    // Alice attempts to send invitation directly to Bob's mailbox - should fail
    await assertFails(
      setDoc(doc(aliceDb, "users/bob/invitations/room1"), {
        roomId: "room1",
        invitedBy: "alice",
        invitedAt: new Date()
      })
    );
  });

  it("should restrict read access of room invites to room members only, and revoke only to owner/admin", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    const bobDb = testEnv.authenticatedContext("bob").firestore();

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      // Alice is owner of room1
      await setDoc(doc(db, "rooms/room1/members/alice"), { uid: "alice", role: "owner" });
      // Bob is non-member (no member document)
      // Create invite document
      await setDoc(doc(db, "rooms/room1/invites/invite1"), { code: "invite1", revoked: false });
    });

    // Alice (member) can read
    await assertSucceeds(getDoc(doc(aliceDb, "rooms/room1/invites/invite1")));
    // Bob (non-member) cannot read
    await assertFails(getDoc(doc(bobDb, "rooms/room1/invites/invite1")));

    // Alice can revoke
    await assertSucceeds(
      setDoc(doc(aliceDb, "rooms/room1/invites/invite1"), { code: "invite1", revoked: true })
    );
  });

  it("should restrict root-level SOS event reads/writes to sender and recipients only", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    const bobDb = testEnv.authenticatedContext("bob").firestore();
    const charlieDb = testEnv.authenticatedContext("charlie").firestore();

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      // Create a universal SOS event where Alice is sender, Bob is recipient, Charlie is neither
      await setDoc(doc(db, "sosEvents/sos1"), {
        senderId: "alice",
        recipients: ["bob"],
        resolved: false,
        acknowledgedBy: []
      });
    });

    // Alice (sender) can read
    await assertSucceeds(getDoc(doc(aliceDb, "sosEvents/sos1")));
    // Bob (recipient) can read
    await assertSucceeds(getDoc(doc(bobDb, "sosEvents/sos1")));
    // Charlie (neither) cannot read
    await assertFails(getDoc(doc(charlieDb, "sosEvents/sos1")));

    // Bob can acknowledge
    await assertSucceeds(
      setDoc(doc(bobDb, "sosEvents/sos1"), {
        senderId: "alice",
        recipients: ["bob"],
        resolved: false,
        acknowledgedBy: ["bob"]
      })
    );

    // Charlie cannot acknowledge
    await assertFails(
      setDoc(doc(charlieDb, "sosEvents/sos1"), {
        senderId: "alice",
        recipients: ["bob"],
        resolved: false,
        acknowledgedBy: ["charlie"]
      })
    );

    // Alice can resolve
    await assertSucceeds(
      setDoc(doc(aliceDb, "sosEvents/sos1"), {
        senderId: "alice",
        recipients: ["bob"],
        resolved: true,
        resolvedBy: "alice",
        acknowledgedBy: ["bob"]
      })
    );
  });

  it("should allow users to perform collection group queries on members for their own UID", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms/room1/members/alice"), { uid: "alice", role: "owner" });
      await setDoc(doc(db, "rooms/room1/members/bob"), { uid: "bob", role: "member" });
    });

    // Alice queries members group for her own uid
    const aliceQuery = query(collectionGroup(aliceDb, "members"), where("uid", "==", "alice"));
    await assertSucceeds(getDocs(aliceQuery));

    // Alice tries to query members group for bob's uid (should fail)
    const aliceQueryBob = query(collectionGroup(aliceDb, "members"), where("uid", "==", "bob"));
    await assertFails(getDocs(aliceQueryBob));
  });
});
