"use client";

import { useSyncExternalStore, type CSSProperties } from "react";
import Image from "next/image";
import { ShaderFill, useWebGPUDevice, type Shader } from "@figma/expressive-components";
import * as clouds from "@/lib/custom-effects/CodeComponentId_d56ec91cd4391861fc67e6ba0236e8768d38a728_8340";

/** Design units of the 1920 x 1080 Figma frame ("Desktop - 1"), in container units of the stage. */
export const u = (n: number) => `${n / 19.2}cqw`;
/** The phone stage is a 1080 x 1920 frame of our own (portrait): the wordmark above, the Doberman in the middle. */
const tu = (n: number) => `${n / 10.8}cqw`;

/** Tops of the tagline lines in the design (px), first line first. Figma's "normal" leading puts the glyphs about 0.1 em lower. */
const LINE_TOPS = [709 + 10, 804 + 10];
/** Tops of the tagline lines on the phone stage. */
const TALL_LINE_TOPS = [545, 612];

type Box = readonly [left: number, top: number, width: number, height: number];

/**
 * Place a layer on both stages: `wide` is the Figma position and size (design px, 1920 x 1080), `tall` the phone
 * position (1080 x 1920). Both go into custom properties and `.hl` (globals.css) picks the pair for the screen, so
 * one DOM serves both and nothing is drawn twice. `tall: null` hides the layer on phones.
 * `depth` is how far the layer moves against the cursor (cursor parallax, globals.css): far layers little, near ones more.
 */
const layer = (wide: Box, tall: Box | null, depth = 0): CSSProperties =>
  ({
    "--d": depth,
    "--wl": u(wide[0]),
    "--wt": u(wide[1]),
    "--ww": u(wide[2]),
    "--wh": u(wide[3]),
    ...(tall ? { "--tl": tu(tall[0]), "--tt": tu(tall[1]), "--tw": tu(tall[2]), "--th": tu(tall[3]) } : {}),
  }) as CSSProperties;
const hideOnTall = (tall: Box | null) => (tall ? "" : " max-md:hidden");

/** Figma's "Phase" of the clouds (evolution, 0-100) and how fast it moves on, per second: a slow change of shape. */
const SKY_PHASE = 49;
const SKY_MORPH_PER_S = 0.02;
/** How fast the clouds pan sideways, in the shader's transform x (%) per second: about 10 px/s on a 1080p screen. */
const SKY_WIND_PER_S = 1.5;
/** The sky is drawn at this share of its size and scaled up: the clouds are soft, so it costs about an eighth of the pixels. */
const SKY_RES = 0.35;
/** Past this much scroll (in viewport heights) the hero has zoomed into the dark: the sky is not drawn any more. */
const SKY_GONE_VIEWPORTS = 2.2;

/** The Figma "Clouds" fill on the sky (node 10:3), with its exact parameters. */
const SKY_PARAMS = {
  warpScale: 28,
  globalTransform: { x: 50, y: 50, radius: 48, angle: 0 },
  coverage: 30,
  warpAmount: 68,
  globalDetail: 43,
  cloudColor: { r: 0.9290000200271606, g: 0.9729999899864197, b: 1, a: 1 },
  stretch: 46,
  shadingVariation: 63,
  density: 26,
  cloudShadowColor: { r: 0.5210232734680176, g: 0.7299797534942627, b: 0.9647435545921326, a: 1 },
  brightness: 25,
  skyColor: {
    stops: [
      { position: 0, color: { r: 0.2084873616695404, g: 0.3541489541530609, b: 0.6346153616905212, a: 1 } },
      { position: 1, color: { r: 0.32899999618530273, g: 0.5879999995231628, b: 0.7960000038146973, a: 1 } },
    ],
  },
  evolution: SKY_PHASE,
};
/** Still, as in Figma (reduced motion). Shader objects stay at module scope so the runtime never sets up again. */
const SKY: Shader = { setup: clouds.setup, render: clouds.render, manifest: clouds.manifest, params: SKY_PARAMS };
/**
 * Drifting: the same shader, marked animated so the runtime repaints every frame. The clouds pan with the wind and
 * slowly change shape. The runtime reads `params` on every render, so getters are enough; the Figma module stays
 * untouched.
 */
const SKY_DRIFT: Shader = {
  setup: clouds.setup,
  render: clouds.render,
  manifest: { ...clouds.manifest, isAnimated: true },
  params: {
    ...SKY_PARAMS,
    get globalTransform() {
      return {
        ...SKY_PARAMS.globalTransform,
        x: SKY_PARAMS.globalTransform.x - (performance.now() / 1000) * SKY_WIND_PER_S,
      };
    },
    get evolution() {
      return SKY_PHASE + (performance.now() / 1000) * SKY_MORPH_PER_S;
    },
  },
};

/**
 * A layer exported from Figma with its shader already applied (dither, chrome metal, stretch). Those shaders need
 * HTML-in-Canvas, which ships only behind a Chrome flag, so they are baked into images. Exports are cut at the frame
 * edge, so each sits where its visible part starts. Not resized by next/image: resampling would smear the dither.
 */
function Baked({
  src,
  wide,
  tall,
  depth = 0,
  className = "",
}: {
  src: string;
  wide: Box;
  tall: Box | null;
  depth?: number;
  className?: string;
}) {
  return (
    <Image
      src={src}
      alt=""
      width={wide[2]}
      height={wide[3]}
      unoptimized
      loading="eager"
      className={`hl max-w-none${hideOnTall(tall)} ${className}`}
      style={layer(wide, tall, depth)}
    />
  );
}

/**
 * Speed lines over the card: [top %, length % of the card, thickness px at 1920, seconds per pass, delay s, tone].
 * Fixed values, not random, so the server and the browser draw the same thing.
 */
const SPEED_LINES: readonly (readonly [number, number, number, number, number, "paper" | "ink" | "alarm"])[] = [
  [3, 46, 4, 1.3, 0, "paper"],
  [8, 22, 2, 0.9, 0.6, "ink"],
  [13, 55, 6, 1.5, 1.1, "paper"],
  [18, 30, 3, 1.0, 0.3, "alarm"],
  [23, 40, 2, 1.2, 1.7, "paper"],
  [28, 26, 2, 0.8, 0.9, "ink"],
  [33, 60, 5, 1.6, 0.2, "paper"],
  [38, 34, 3, 1.1, 1.4, "alarm"],
  [43, 48, 4, 1.4, 2.2, "paper"],
  [48, 20, 2, 0.7, 0.5, "ink"],
  [53, 52, 6, 1.5, 1.0, "paper"],
  [58, 28, 3, 1.0, 1.9, "alarm"],
  [63, 44, 3, 1.3, 0.1, "paper"],
  [68, 24, 2, 0.8, 1.3, "ink"],
  [73, 58, 5, 1.6, 2.4, "paper"],
  [78, 32, 3, 1.1, 0.7, "alarm"],
  [83, 46, 4, 1.4, 1.6, "paper"],
  [88, 22, 2, 0.9, 0.4, "ink"],
  [93, 50, 4, 1.5, 2.0, "paper"],
];

/** Thin lines that streak across the card from right to left, so the Doberman reads as moving fast. */
function SpeedLines() {
  return (
    <div
      aria-hidden="true"
      className="hl intro-fade overflow-hidden"
      style={layer([100, 330, 1740, 660], [150, 300, 780, 300], 0.2)}
    >
      {SPEED_LINES.map(([top, length, thick, secs, delay, tone]) => (
        <span
          key={top}
          className={`speed-line speed-line-${tone}`}
          style={
            {
              top: `${top}%`,
              "--len": `${length}%`,
              "--thick": `${(thick / 19.2).toFixed(3)}cqw`,
              animationDuration: `${secs}s`,
              animationDelay: `${delay}s`,
            } as CSSProperties
          }
        />
      ))}
    </div>
  );
}

/**
 * The two aviator lenses in `dog-face.webp`, traced by hand from the image (1440 x 2253) as percentages of it, so a
 * shine can sit inside the glass only. Left lens first.
 */
const LENSES = [
  "polygon(13.89% 47.71%, 20.83% 47.14%, 27.08% 47.40%, 29.03% 48.82%, 28.89% 51.04%, 27.43% 53.93%, 24.31% 56.81%, 20.83% 58.81%, 17.36% 59.92%, 14.93% 59.48%, 13.33% 56.81%, 12.85% 52.82%, 13.06% 49.27%)",
  "polygon(36.11% 47.05%, 43.06% 46.60%, 51.39% 46.69%, 56.25% 47.40%, 58.33% 49.49%, 58.47% 52.37%, 56.94% 55.48%, 54.17% 58.14%, 50.00% 59.92%, 45.83% 60.36%, 41.67% 59.70%, 38.54% 57.70%, 36.46% 55.04%, 35.28% 51.49%, 35.42% 48.38%)",
];

const noSubscribe = () => () => {};
const REDUCED = "(prefers-reduced-motion: reduce)";
const onMotionChange = (fn: () => void) => {
  const mq = window.matchMedia(REDUCED);
  mq.addEventListener("change", fn);
  return () => mq.removeEventListener("change", fn);
};
const onScroll = (fn: () => void) => {
  window.addEventListener("scroll", fn, { passive: true });
  window.addEventListener("resize", fn);
  return () => {
    window.removeEventListener("scroll", fn);
    window.removeEventListener("resize", fn);
  };
};

/**
 * The live cloud fill with the design's 20% shade, inside the white frame; shown once the GPU device is ready. It
 * drifts unless motion is reduced, and is taken down once the hero has scrolled into the dark, so it never draws
 * frames nobody sees (the baked sky under it is what shows if it is put back late).
 */
function LiveSky() {
  const { device } = useWebGPUDevice();
  const still = useSyncExternalStore(
    onMotionChange,
    () => window.matchMedia(REDUCED).matches,
    () => true,
  );
  const inView = useSyncExternalStore(
    onScroll,
    () => window.scrollY < window.innerHeight * SKY_GONE_VIEWPORTS,
    () => true,
  );
  if (!device || !inView) return null;
  return (
    <div className="absolute inset-0 overflow-hidden border-solid border-white" style={{ borderWidth: "var(--sky-b)" }}>
      <ShaderFill
        shader={still ? SKY : SKY_DRIFT}
        className="absolute left-0 top-0 origin-top-left"
        style={{ width: `${SKY_RES * 100}%`, height: `${SKY_RES * 100}%`, scale: 1 / SKY_RES }}
      />
      <div className="absolute inset-0 bg-black/20" />
    </div>
  );
}

/**
 * The hero art from Figma (file "Untitled", frame "Desktop - 1"), layer for layer in the design's order. The sky is
 * the live Figma cloud shader where WebGPU is available; elsewhere (and until the GPU is ready) it is the baked
 * export, which also carries the dither. Text stays real text.
 */
export function HeroArt({ lines }: { lines: string[] }) {
  // asked only where the browser has WebGPU at all, so others do not log a failed device request
  const hasGpu = useSyncExternalStore(
    noSubscribe,
    () => "gpu" in navigator && !!navigator.gpu,
    () => false,
  );

  return (
    <>
      {/* 10:3 sky: baked (cloud fill + dither + 20% shade + white frame). On phones it is scaled up so the frame falls outside the stage. */}
      <Baked src="/img/hero/sky.webp" wide={[0, 0, 1920, 1080]} tall={[-1207, -21.6, 3494, 1965.6]} />
      {hasGpu && <LiveSky />}
      <div aria-hidden="true" className="hero-light" />

      {/* 15:2 birds, small and soft, far away */}
      <div className="hl intro-fade blur-[2px]" style={layer([369, 30, 372.364, 180], [620, 150, 300, 145], 0.1)}>
        <Image src="/img/hero/birds.webp" alt="" fill sizes="20vw" className="object-contain" />
      </div>
      {/* 10:120 chrome card (with its drop shadow) */}
      <Baked src="/img/hero/card.webp" wide={[86, 316, 1776, 730]} tall={[140, 290, 800, 329]} depth={0.15} />
      {/* 9:2 Doberman, stretched into motion streaks (wide stage only: the streaks run sideways) */}
      <Baked src="/img/hero/dog-stretch.webp" wide={[197, 0, 1608, 1033]} tall={null} depth={0.25} className="intro-fade" />
      <SpeedLines />

      {/* 14:7 and 14:13: lines right-aligned to x 1100, their tops at 709 and 804. On phones they are centred under the wordmark. */}
      <p data-part="type" className="hero-type absolute inset-0 font-coolvetica text-black">
        {lines.map((line, i) => (
          <span
            key={line}
            className="hero-tag intro-tag block whitespace-nowrap leading-none"
            style={{ "--wt": u(LINE_TOPS[i]), "--tt": tu(TALL_LINE_TOPS[i]) } as CSSProperties}
          >
            {line}
          </span>
        ))}
      </p>

      {/* 14:11 birds, mirrored, flying in from the top right */}
      <div className="hl intro-fade -scale-x-100 max-md:hidden" style={layer([1557, -52, 585, 282.788], null, 0.2)}>
        <Image src="/img/hero/birds.webp" alt="" fill sizes="30vw" className="object-contain" />
      </div>
      {/* 10:97 cloud, right */}
      <Baked src="/img/hero/cloud-right.webp" wide={[1342, 74, 578, 348]} tall={[690, 60, 420, 253]} depth={1} className="edge-r" />
      {/* 10:85 Doberman. On phones it sits in the middle, below the wordmark. */}
      {/* It fades in on load, then breathes and sways a little (globals.css); each motion sits on its own wrapper. */}
      <div className="hl intro-dog" style={layer([1117, -104, 727, 1137.452], [90, 640, 900, 1408], 0.75)}>
        <div className="dog-sway absolute inset-0">
          <div className="dog-breathe absolute inset-0">
            <Image
              src="/img/hero/dog-face.webp"
              alt="A Doberman in orange-tinted aviator sunglasses, on guard"
              fill
              priority
              sizes="(min-width: 768px) 40vw, 90vw"
            />
            {LENSES.map((clip) => (
              <div key={clip} aria-hidden="true" className="lens" style={{ clipPath: clip }}>
                <span className="lens-sheen" />
                <span className="lens-glint" />
              </div>
            ))}
          </div>
        </div>
      </div>
      {/* 10:99 cloud, bottom left */}
      <Baked src="/img/hero/cloud-bottom.webp" wide={[0, 757, 692, 323]} tall={[-220, 1650, 692, 323]} depth={1.25} className="edge-bl" />

      {/* 13:3, 13:4, 14:5: the wordmark, its "o" a red no-entry sign. Phone positions are the wide ones at 0.6566. */}
      <h1 data-part="type" className="absolute inset-0">
        <span className="sr-only">nothief</span>
        <Image
          src="/img/hero/nothief.svg"
          alt=""
          width={974.692}
          height={221.949}
          unoptimized
          priority
          className="hl intro-mark max-w-none"
          style={layer([140.45, 381.26, 974.692, 221.949], [220, 360, 640, 146], 0.45)}
        />
        <span
          className="hl intro-ring flex items-center justify-center"
          style={layer([345.86, 450.86, 137.133, 137.133], [354.9, 405.7, 90, 90], 0.45)}
        >
          <span className="hero-slash block -rotate-45 bg-[red]" />
        </span>
        {/* the sign pulses like a siren every few seconds: two red rings spread out from it */}
        <span aria-hidden="true" className="hl" style={layer([329, 434, 169, 169], [343.8, 394.6, 111, 111], 0.45)}>
          <span className="hero-siren" />
          <span className="hero-siren hero-siren-late" />
        </span>
        <Image
          src="/img/hero/no-entry-ring.svg"
          alt=""
          width={169}
          height={169}
          unoptimized
          className="hl intro-ring max-w-none"
          style={layer([329, 434, 169, 169], [343.8, 394.6, 111, 111], 0.45)}
        />
      </h1>

      {/* 14:8 cloud, top left, in front of everything */}
      <Baked src="/img/hero/cloud-top.webp" wide={[0, 0, 817, 451]} tall={[-180, -30, 640, 353]} depth={1.5} className="edge-tl" />
    </>
  );
}
