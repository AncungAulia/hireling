"use client";

import { useEffect, useRef } from "react";
import { cn } from "@/lib/utils";

/** Width of one rib, the same as the CSS `background-size` of the flute classes. */
const PERIOD = 16.3636;
/** Radius of the bend around the cursor, in CSS px. */
const RADIUS = 240;

// Rib colour stops (position, then RGBA), five per pattern, the same as `--hero-flute` and
// `--section-flute` in globals.css. Both patterns share the light theme's stops.
const LIGHT = [
  [0, 1, 1, 1, 0.7],
  [0.35, 1, 1, 1, 0],
  [0.75, 0.56, 0.635, 1, 0.08],
  [1, 0.435, 0.5, 0.94, 0.3],
  [1, 0.435, 0.5, 0.94, 0.3],
];
const STOPS = {
  hero: {
    dark: [
      [0, 1, 1, 1, 0.18],
      [0.18, 1, 1, 1, 0.04],
      [0.5, 0, 0, 0, 0],
      [0.88, 0, 0, 0, 0.35],
      [1, 0, 0, 0, 0.7],
    ],
    light: LIGHT,
  },
  section: {
    dark: [
      [0, 1, 1, 1, 0.08],
      [0.5, 0, 0, 0, 0],
      [1, 0, 0, 0, 0.5],
      [1, 0, 0, 0, 0.5],
      [1, 0, 0, 0, 0.5],
    ],
    light: LIGHT,
  },
};

const VERT = `#version 300 es
in vec2 a;
void main() { gl_Position = vec4(a, 0.0, 1.0); }`;

// Each pixel reads the rib pattern at a displaced x: a lens that spreads the ribs around the
// cursor (so they bow outward) plus a drag along the cursor's horizontal speed.
const FRAG = `#version 300 es
precision highp float;
uniform vec2 uSize;
uniform float uDpr;
uniform vec2 uMouse;
uniform float uVel;
uniform float uAmp;
uniform vec4 uC[5];
uniform float uS[5];
out vec4 o;

vec4 rib(float t) {
  vec4 c = uC[0];
  for (int i = 1; i < 5; i++) {
    float k = clamp((t - uS[i - 1]) / max(uS[i] - uS[i - 1], 1e-4), 0.0, 1.0);
    c = t >= uS[i - 1] ? mix(uC[i - 1], uC[i], k) : c;
  }
  return c;
}

void main() {
  vec2 p = vec2(gl_FragCoord.x, uSize.y * uDpr - gl_FragCoord.y) / uDpr;
  vec2 d = p - uMouse;
  float g = exp(-dot(d, d) / (${RADIUS.toFixed(1)} * ${RADIUS.toFixed(1)})) * uAmp;
  float x = uMouse.x + d.x * (1.0 - 0.55 * g) - uVel * 9.0 * g;
  float u = x / ${PERIOD};
  float t = fract(u);
  // Soften the hard edge between two ribs so the bent edge does not alias.
  float e = fwidth(u) * 1.5;
  vec4 c = mix(rib(t), uC[0], smoothstep(1.0 - e, 1.0, t));
  o = c;
}`;

/** Stops converted to premultiplied colour, which is how CSS interpolates gradients. */
function upload(gl: WebGL2RenderingContext, prog: WebGLProgram, stops: number[][]) {
  const colours = stops.flatMap(([, r, g, b, a]) => [r * a, g * a, b * a, a]);
  gl.uniform4fv(gl.getUniformLocation(prog, "uC"), colours);
  gl.uniform1fv(
    gl.getUniformLocation(prog, "uS"),
    stops.map(([s]) => s),
  );
}

/**
 * Fluted glass (`.hero-flutes` or `.section-flutes`). The CSS ribs are the base; on a device with
 * a fine pointer and motion allowed, a WebGL layer draws the same ribs and bends them around the
 * cursor.
 * The bend shows only while the cursor moves and fades once it rests. It draws only while the cursor moves or the bend settles, and only while the hero is on screen.
 */
export function FluteField({
  variant = "hero",
  className,
}: {
  variant?: keyof typeof STOPS;
  className?: string;
}) {
  const field = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const host = field.current;
    const cv = canvas.current;
    const ok = matchMedia(
      "(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)",
    ).matches;
    if (!host || !cv || !ok) return;
    const context = cv.getContext("webgl2", { premultipliedAlpha: true, antialias: false });
    if (!context) return;
    const gl: WebGL2RenderingContext = context;

    const shader = (type: number, src: string) => {
      const s = gl.createShader(type)!;
      gl.shaderSource(s, src);
      gl.compileShader(s);
      return s;
    };
    const prog = gl.createProgram()!;
    gl.attachShader(prog, shader(gl.VERTEX_SHADER, VERT));
    gl.attachShader(prog, shader(gl.FRAGMENT_SHADER, FRAG));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return;
    gl.useProgram(prog);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    const at = (name: string) => gl.getUniformLocation(prog, name);
    const uSize = at("uSize");
    const uDpr = at("uDpr");
    const uMouse = at("uMouse");
    const uVel = at("uVel");
    const uAmp = at("uAmp");

    const root = document.documentElement;
    const setTheme = () =>
      upload(gl, prog, STOPS[variant][root.dataset.theme === "light" ? "light" : "dark"]);
    setTheme();
    const themeWatch = new MutationObserver(() => {
      setTheme();
      draw();
    });
    themeWatch.observe(root, { attributes: true, attributeFilter: ["data-theme"] });

    let w = 0;
    let h = 0;
    let dpr = 1;
    const resize = () => {
      const box = host.getBoundingClientRect();
      w = box.width;
      h = box.height;
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      cv.width = Math.round(w * dpr);
      cv.height = Math.round(h * dpr);
      gl.viewport(0, 0, cv.width, cv.height);
      draw();
    };

    // Target and eased state: cursor position, horizontal speed, and how present the bend is.
    // The bend lives only while the cursor moves: each move sets it to full, then it fades out.
    const target = { x: 0, y: 0, amp: 0 };
    const now = { x: 0, y: 0, vel: 0, amp: 0 };
    let frame = 0;
    let visible = true;

    function draw() {
      gl.uniform2f(uSize, w, h);
      gl.uniform1f(uDpr, dpr);
      gl.uniform2f(uMouse, now.x, now.y);
      gl.uniform1f(uVel, now.vel);
      gl.uniform1f(uAmp, now.amp);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    }

    const tick = () => {
      const px = now.x;
      now.x += (target.x - now.x) * 0.14;
      now.y += (target.y - now.y) * 0.14;
      now.vel += (now.x - px - now.vel) * 0.2;
      target.amp *= 0.9;
      now.amp += (target.amp - now.amp) * 0.12;
      draw();
      const settled =
        Math.abs(target.x - now.x) < 0.1 &&
        Math.abs(target.y - now.y) < 0.1 &&
        Math.abs(now.vel) < 0.01 &&
        target.amp < 0.002 &&
        now.amp < 0.002;
      frame = settled || !visible ? 0 : requestAnimationFrame(tick);
    };
    const wake = () => {
      if (!frame && visible) frame = requestAnimationFrame(tick);
    };

    const onMove = (event: PointerEvent) => {
      const box = host.getBoundingClientRect();
      const x = event.clientX - box.left;
      const y = event.clientY - box.top;
      // Near counts as inside: a neighbouring field bends too, so the ribs stay joined where two
      // sections meet.
      const inside =
        x >= -RADIUS && y >= -RADIUS * 2 && x <= box.width + RADIUS && y <= box.height + RADIUS * 2;
      if (inside && now.amp < 0.01) {
        // Enter from where the cursor is, so the bend does not sweep in from the last point.
        now.x = x;
        now.y = y;
      }
      target.x = x;
      target.y = y;
      target.amp = inside ? 1 : 0;
      wake();
    };
    const onLeave = () => {
      target.amp = 0;
      wake();
    };

    const sizeWatch = new ResizeObserver(resize);
    sizeWatch.observe(host);
    const seen = new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting;
      if (visible) wake();
    });
    seen.observe(host);
    window.addEventListener("pointermove", onMove, { passive: true });
    document.documentElement.addEventListener("pointerleave", onLeave);
    resize();
    host.dataset.live = "";

    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("pointermove", onMove);
      document.documentElement.removeEventListener("pointerleave", onLeave);
      sizeWatch.disconnect();
      seen.disconnect();
      themeWatch.disconnect();
      delete host.dataset.live;
      gl.getExtension("WEBGL_lose_context")?.loseContext();
    };
  }, [variant]);

  return (
    <div
      ref={field}
      aria-hidden
      className={cn(`${variant}-flutes`, className ?? "absolute inset-0")}
    >
      <canvas ref={canvas} className="absolute inset-0 size-full" />
    </div>
  );
}
