import type { Hash } from "viem";
import { type AppChainId, baseSepolia, lasna } from "./chains";

// Gate G1, run 2 (26 Nov 2026): the basic loop and the keeperless `Progress` loop. A testnet drill played by the team.
// Hashes copied from `docs/gates.md` (G1 run 2 table). The panel reads every receipt and block on-chain; nothing below
// is shown without that read.

export type EvidenceStep = {
  label: string;
  chainId: AppChainId;
  hash: Hash;
  kind: "origin" | "reactive" | "callback";
};

export const G1_RUN2: readonly EvidenceStep[] = [
  {
    label: "Ping(3), origin",
    chainId: baseSepolia.id,
    hash: "0x7e2571adf2638b371b75016eae27e2790a57c1cea26c6e1c98160075a0ebdc03",
    kind: "origin",
  },
  {
    label: "Reactive tx, round 3",
    chainId: lasna.id,
    hash: "0x69142fa0d52fc8745951c2ba021c768effa302055c754588823fff59635b2a67",
    kind: "reactive",
  },
  {
    label: "Callback onRound(3)",
    chainId: baseSepolia.id,
    hash: "0x771bf2c27ad99bdc7cce61fd67ffc850809ef31dcbca31a5aafc2b369b0dd392",
    kind: "callback",
  },
  {
    label: "Reactive tx, round 2",
    chainId: lasna.id,
    hash: "0x7f38f484c71ac9d430b27f3302c7a7e3d627f3824beeaeba36c640c9d9cab79e",
    kind: "reactive",
  },
  {
    label: "Callback onRound(2)",
    chainId: baseSepolia.id,
    hash: "0x807e41331509ee94af4170fc1070fa270ce4cf7b5d87ee869be4b89bb744b12a",
    kind: "callback",
  },
  {
    label: "Reactive tx, round 1",
    chainId: lasna.id,
    hash: "0x83c3f7f0de2edfd07709cb4593b254108eb56abf194e5ce918aed75c4cbcde37",
    kind: "reactive",
  },
  {
    label: "Callback onRound(1)",
    chainId: baseSepolia.id,
    hash: "0xb953f95bf0a43aa01f931a601afd823d5e4a370774179b3bdff0c209c71a5669",
    kind: "callback",
  },
];

export const GATES_DOC_URL = "https://github.com/razaqialkautsar/nothief/blob/main/docs/gates.md#g1";

/** One alarm or confirmation measured end to end: the origin event, the reactive tx, and the callback. */
export type AlarmRun = {
  label: string;
  trigger: "S1 peer change" | "S2 fake mint";
  origin: EvidenceStep;
  reactive: EvidenceStep;
  callback: EvidenceStep;
};

// `AlarmReactive` on testnet, 2 Dec 2026 (`docs/gates.md`, "AlarmReactive on testnet"). Drills played by the team.
// The executor was `AlarmProbe`, a stand-in that receives the callback and swaps nothing. Hashes copied from the doc;
// every time shown is read from the receipt's block on-chain.
export const ALARM_RUNS: readonly AlarmRun[] = [
  {
    label: "Run 1",
    trigger: "S1 peer change",
    origin: {
      label: "setPeer(40161, AttackerPeer)",
      chainId: baseSepolia.id,
      hash: "0x78484d3b12d5da0495975f7f2fb1d260fb070652fc0fd0f8d2e833133cc45d3e",
      kind: "origin",
    },
    reactive: {
      label: "Alarm, CallbackRequested",
      chainId: lasna.id,
      hash: "0xea94d6831d64ecb5d6d63fc5a4d86e81f91db7cd23d088d9139d826cef0b7866",
      kind: "reactive",
    },
    callback: {
      label: "onAlarm",
      chainId: baseSepolia.id,
      hash: "0x6e698e6794a016f3230a564cb0ba88673577e71bf60c9b2f70e756e8ff0ffeab",
      kind: "callback",
    },
  },
  {
    label: "Run 2",
    trigger: "S1 peer change",
    origin: {
      label: "setPeer(40161, AttackerPeer)",
      chainId: baseSepolia.id,
      hash: "0x643a9ab77344fbd34d230d081645cb5bea1576f0a8a3e842435870d9d26cf021",
      kind: "origin",
    },
    reactive: {
      label: "Alarm, CallbackRequested",
      chainId: lasna.id,
      hash: "0xa8f2f6df67ca73e6dcd1f2b7b8773406adf52d6d5ed56407e4b65a6bd0be45b7",
      kind: "reactive",
    },
    callback: {
      label: "onAlarm",
      chainId: baseSepolia.id,
      hash: "0x903dfff3c991a4f2e25c53540a721bf787dc75c2b2dd0b2d019d987420c93269",
      kind: "callback",
    },
  },
  {
    label: "Run 2",
    trigger: "S2 fake mint",
    origin: {
      label: "OFTReceived from EID 40161",
      chainId: baseSepolia.id,
      hash: "0xd54dd60a9210af57c4f77bebab6ae6e30f6c201fb29bba2eba53a2865d3c735e",
      kind: "origin",
    },
    reactive: {
      label: "S2Confirmed, CallbackRequested",
      chainId: lasna.id,
      hash: "0x7b2c4362a1c5f608f924873b2fc0ed9a88c6dfe533e640b4cd1d2e0513892baf",
      kind: "reactive",
    },
    callback: {
      label: "onConfirm",
      chainId: baseSepolia.id,
      hash: "0xa6738616275f4587b2dec385da4976c86ac212c2abd511281f4abc362db882fd",
      kind: "callback",
    },
  },
];

export const ALARM_RUNS_DOC_URL =
  "https://github.com/razaqialkautsar/nothief/blob/main/docs/gates.md#alarmreactive-on-testnet-2-dec-2026";
