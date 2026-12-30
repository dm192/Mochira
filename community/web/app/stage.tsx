import { useEffect, useRef, useState } from "react";
import { call, Item, Preview, png } from "./api";
import { Play } from "lucide-react";
import { T } from "./language";

// Use an original neutral pointer when a motion has no bundled cursor.
export function Pointer({ image }: { image?: string }) {
  return image ? (
    <img alt="" draggable={false} src={png(image)} />
  ) : (
    <svg aria-hidden viewBox="0 0 100 100">
      <path
        d="M20 11 Q18 5 25 9 L88 53 Q94 58 85 60 L59 65 Q56 65 54 69 L41 91 Q37 97 34 89Z"
        fill="currentColor"
        stroke="white"
        strokeWidth="6"
        strokeLinejoin="round"
      />
    </svg>
  );
}
export function Art({ item }: { item: Item }) {
  const effects = item.effects || [];
  return (
    <div className={"art " + (effects[0] || item.category)} aria-hidden>
      {effects.includes("ripple") && (
        <>
          <i />
          <i />
          <i />
        </>
      )}
      {effects.includes("particles") &&
        Array.from({ length: 12 }, (_, i) => (
          <em
            key={i}
            style={{
              transform:
                "rotate(" +
                i * 30 +
                "deg) translateY(-" +
                (55 + (i % 3) * 9) +
                "px) scale(" +
                (0.6 + (i % 4) * 0.2) +
                ")",
            }}
          />
        ))}
      {effects.includes("trail") &&
        [3, 2, 1].map((i) => (
          <div
            className="echo"
            key={i}
            style={{
              opacity: 0.6 - i * 0.14,
              transform: "translate(" + i * 18 + "px," + i * 5 + "px) scale(" + (1 - 0.1 * i) + ")",
            }}
          >
            <Pointer />
          </div>
        ))}
      <div className="cursor">
        <Pointer
          image={
            item.thumbnail || item.preview?.images[item.preview.manifest.cursor?.default?.image || ""]
          }
        />
      </div>
    </div>
  );
}

// A single animation clock per visible stage. Static poses do not keep
// scheduling frames, and the optional effects never gate pointer updates.
export function Stage({ data, t, auto = false }: { data: Preview; t: T; auto?: boolean }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const canvas = ref.current!,
      ctx = canvas.getContext("2d")!;
    const cache = new Map<string, HTMLImageElement>();
    const role = data.manifest.cursor?.default,
      frames = role?.frames || [role?.image];
    const effects = data.motion.effects || [];
    const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
    let visible = false,
      raf = 0,
      w = 0,
      h = 0,
      phase = "idle",
      button = "left",
      start = 0,
      origin = 0,
      held = 0;
    let x = 0,
      y = 0,
      px = 0,
      py = 0;
    const trail: number[][] = [];
    function schedule() {
      if (visible && !document.hidden && !raf) raf = requestAnimationFrame(draw);
    }
    function image(name?: string) {
      if (!name || !data.images[name]) return;
      if (!cache.has(name)) {
        const img = new Image();
        img.onload = schedule;
        img.src = png(data.images[name]);
        cache.set(name, img);
      }
      const img = cache.get(name)!;
      return img.naturalWidth ? img : undefined;
    }
    // Effect clocks outlive the cursor's phase. A new press starts a clean gesture.
    const starts = new Map<string, number>([["idle", performance.now()]]);
    function enter(next: string) {
      if (next === "press" || next === "cancel") starts.clear();
      if (next === "release") starts.delete("drag");
      starts.set(next, performance.now());
      phase = next;
      start = performance.now();
      schedule();
    }
    const buffer = document.createElement("canvas");
    buffer.width = buffer.height = 192;
    const g = buffer.getContext("2d")!;
    const arrow = new Path2D(
      "M20 11 Q18 5 25 9 L88 53 Q94 58 85 60 L59 65 Q56 65 54 69 L41 91 Q37 97 34 89Z",
    );
    function draw(now: number) {
      raf = 0;
      if (!visible || !w || !h) return;
      if (!origin) origin = now;
      if (auto && !reduce && !held && phase === "idle" && now === origin) {
        button = data.motion.buttons?.[0] || "left";
        enter("press");
      }
      if (auto && !held && !reduce && now - origin > 780 && phase !== "release" && phase !== "idle")
        enter("release");
      const track = data.timeline[button][phase];
      const elapsed = track.duration ? Math.max(0, (now - start) / track.duration) : 1;
      const p = track.loop === 0 || elapsed < track.loop ? elapsed % 1 : 1;
      const f = track.frames[Math.round(p * (track.frames.length - 1))];
      const size = Math.min(104, h * 0.44, w * 0.4);
      const cx = x + f.x,
        cy = y + f.y;
      ctx.clearRect(0, 0, w, h);
      let pending = false;
      const enabled = data.motion.buttons?.some((b) => button === b || button === "both") ?? true;
      const split = data.motion.cursorIndex ?? effects.length;
      const paintLayers = (front: boolean) => {
        if (!enabled) return;
        for (const [index, fx] of effects.entries()) {
          const independent = !!fx.samples;
          if (front !== (independent ? index >= split : fx.type === "sprite")) continue;
          let sample = f,
            progress = p;
          if (independent) {
            const began = starts.get(fx.trigger!);
            if (began === undefined || !fx.buttons?.includes(button)) continue;
            progress = (now - began - (fx.delay ?? 0)) / fx.duration!;
            if (progress >= 1) continue;
            pending = true;
            if (progress < 0) continue;
            sample = fx.samples![Math.round(64 * progress)];
          } else if (phase === "idle") continue;
          const color = independent ? sample.color : fx.color || sample.color;
          const radius = independent ? sample.radius : sample.radius || (fx.radius || 76) * progress;
          ctx.save();
          ctx.translate(x + sample.x, y + sample.y);
          if (independent) {
            ctx.rotate((sample.rotation * Math.PI) / 180);
            ctx.scale(sample.scale, sample.scale);
          }
          ctx.fillStyle = ctx.strokeStyle = color;
          ctx.globalAlpha = sample.opacity * (independent || fx.type === "sprite" ? 1 : 1 - progress);
          if (fx.type === "ripple") {
            ctx.lineWidth = sample.width || fx.width || 3;
            ctx.beginPath();
            ctx.arc(0, 0, radius, 0, 2 * Math.PI);
            ctx.stroke();
          } else if (fx.type === "particles") {
            let seed = fx.seed ?? 7;
            const random = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296;
            for (let i = 0; i < (fx.count ?? 24); i++) {
              const angle = random() * Math.PI * 2,
                r = radius * (0.25 + random());
              ctx.beginPath();
              ctx.arc(Math.cos(angle) * r, Math.sin(angle) * r, 1 + 3 * random(), 0, 2 * Math.PI);
              ctx.fill();
            }
          } else if (fx.type === "trail") {
            const n = Math.min(trail.length, fx.length ?? 16);
            for (let i = 0; i < n; i++) {
              const [tx, ty] = trail[trail.length - i - 1];
              ctx.globalAlpha =
                (1 - i / n) * (independent ? sample.opacity : 0.65 * (phase === "release" ? 1 - p : 1));
              ctx.beginPath();
              ctx.arc(tx - x, ty - y, 8 * (1 - i / n), 0, 2 * Math.PI);
              ctx.fill();
            }
          } else if (fx.type === "sprite" && fx.textures?.length) {
            const img = image(fx.textures[Math.round(sample.frame) % fx.textures.length]);
            if (img) ctx.drawImage(img, -32, -32, 64, 64);
          }
          ctx.restore();
        }
      };
      paintLayers(false);
      const idx =
        frames.length > 1 && !reduce
          ? Math.floor((now - origin) / (role?.period || 80)) % frames.length
          : 0;
      // Load the next frame early. The manifest period is per frame.
      if (frames.length > 1 && !reduce) image(frames[(idx + 1) % frames.length]);
      const icon = image(frames[idx]) || image(frames[0]);
      g.clearRect(0, 0, 192, 192);
      if (icon) g.drawImage(icon, 0, 0, 192, 192);
      else {
        g.save();
        g.scale(1.92, 1.92);
        g.fillStyle = "#2a203a";
        g.strokeStyle = "#fff";
        g.lineJoin = "round";
        g.lineWidth = 6;
        g.fill(arrow);
        g.stroke(arrow);
        g.restore();
      }
      g.save();
      g.globalCompositeOperation = "source-atop";
      g.fillStyle = f.color;
      g.globalAlpha = f.tint;
      g.fillRect(0, 0, 192, 192);
      g.restore();
      ctx.save();
      ctx.translate(cx, cy);
      ctx.rotate((f.rotation * Math.PI) / 180);
      ctx.scale(f.scale, f.scale);
      ctx.globalAlpha = f.opacity;
      ctx.shadowBlur = 12;
      ctx.shadowOffsetY = 5;
      ctx.shadowColor = "#3e163633";
      ctx.drawImage(buffer, -size / 2, -size / 2, size, size);
      ctx.restore();
      paintLayers(true);
      if (p === 1 && phase === "press") enter("hold");
      else if (p === 1 && (phase === "release" || phase === "cancel")) {
        enter("idle");
      }
      if (pending || p < 1 || (!reduce && frames.length > 1) || (auto && !reduce && now - origin < 800))
        schedule();
    }
    function down(e: PointerEvent) {
      if (e.button !== 0 && e.button !== 2) return;
      canvas.setPointerCapture(e.pointerId);
      held = e.buttons;
      button = held === 3 ? "both" : held === 2 ? "right" : "left";
      x = px = e.offsetX;
      y = py = e.offsetY;
      trail.length = 0;
      enter("press");
    }
    function move(e: PointerEvent) {
      if (!held) return;
      if ((e.buttons & 3) !== held) {
        if (!e.buttons) {
          up();
          return;
        }
        held = e.buttons & 3;
        button = held === 3 ? "both" : held === 2 ? "right" : "left";
        enter("press");
      }
      if (Math.hypot(e.offsetX - px, e.offsetY - py) < 4 && phase !== "drag") return;
      x = Math.max(0, Math.min(w, e.offsetX));
      y = Math.max(0, Math.min(h, e.offsetY));
      trail.push([x, y]);
      if (trail.length > 128) trail.shift();
      if (phase !== "drag") enter("drag");
      else schedule();
    }
    function up() {
      if (held) {
        held = 0;
        enter("release");
      }
    }
    function cancel() {
      held = 0;
      enter("cancel");
    }
    function key(e: KeyboardEvent) {
      if (["Enter", " "].includes(e.key)) {
        e.preventDefault();
        if (e.type === "keyup") up();
        else if (!e.repeat) {
          held = 1;
          button = "left";
          enter("press");
        }
      }
    }
    const resize = new ResizeObserver(() => {
      w = canvas.clientWidth;
      h = canvas.clientHeight;
      x = w / 2;
      y = h / 2;
      const d = Math.min(2, devicePixelRatio);
      canvas.width = w * d;
      canvas.height = h * d;
      ctx.setTransform(d, 0, 0, d, 0, 0);
      schedule();
    });
    const observer = new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting;
      if (!visible) {
        cancelAnimationFrame(raf);
        raf = 0;
      } else schedule();
    });
    resize.observe(canvas);
    observer.observe(canvas);
    const events = {
      pointerdown: down,
      pointermove: move,
      pointerup: up,
      pointercancel: cancel,
      lostpointercapture: up,
      keydown: key,
      keyup: key,
      blur: cancel,
    };
    for (const [name, fn] of Object.entries(events)) canvas.addEventListener(name, fn as EventListener);
    document.addEventListener("visibilitychange", schedule);
    return () => {
      visible = false;
      observer.disconnect();
      resize.disconnect();
      cancelAnimationFrame(raf);
      document.removeEventListener("visibilitychange", schedule);
      for (const [name, fn] of Object.entries(events))
        canvas.removeEventListener(name, fn as EventListener);
    };
  }, [data, auto]);
  return (
    <canvas
      ref={ref}
      role="button"
      aria-label={t("try")}
      tabIndex={0}
      onContextMenu={(e) => e.preventDefault()}
    />
  );
}

export function TilePreview({ item, t, hero = false }: { item: Item; t: T; hero?: boolean }) {
  const [active, set] = useState(hero),
    [data, load] = useState<Preview>(),
    [error, fail] = useState(false);
  useEffect(() => {
    if (!active || data) return;
    const ctrl = new AbortController();
    const timer = setTimeout(
      () =>
        call<Item>("versions/" + item.id, "GET", undefined, ctrl.signal)
          .then((x) => load(x.preview))
          .catch(() => {
            if (!ctrl.signal.aborted) fail(true);
          }),
      hero ? 0 : 130,
    );
    return () => {
      clearTimeout(timer);
      ctrl.abort();
    };
  }, [active, item.id, data, hero]);
  return (
    <div
      className="tilepreview"
      onPointerEnter={(e) => {
        if (e.pointerType === "mouse") set(true);
      }}
      onPointerLeave={(e) => {
        if (!hero && e.pointerType === "mouse") set(false);
      }}
    >
      {active && data ? <Stage data={data} t={t} auto={!hero} /> : <Art item={item} />}
      {!hero && (
        <button
          type="button"
          className="play"
          aria-label={t("preview")}
          onClick={() => {
            fail(false);
            set(!active);
          }}
        >
          {active ? "×" : <Play size={14} fill="currentColor" />}
        </button>
      )}
      {error && <small>{t("error")}</small>}
    </div>
  );
}
