import { useEffect, useRef, useState } from "react";
import { ArrowUpRight, MonitorDown, Apple, Laptop, Download, Copy, ExternalLink } from "lucide-react";
import { Item, call } from "./api";
import { Modal } from "./dialogs";
import { T } from "./language";

export function Install({ item, t }: { item: Item; t: T }) {
  const [open, show] = useState(false),
    [copied, set] = useState(false);
  const mobile =
    /Android|iPhone|iPad|iPod/i.test(navigator.userAgent) ||
    (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const link =
    "mochira://install?" +
    new URLSearchParams({ store: location.origin, work: item.work, version: String(item.id) });
  const launcher = useRef<HTMLIFrameElement>(null);
  const direct = "/api/v1/versions/" + item.id + "/download";
  function launch() {
    show(true);
    // A blocked external scheme can replace the entire tab with a browser
    // error. Keep the fallback dialog in the top document on every attempt.
    if (!mobile && launcher.current) launcher.current.src = link;
  }
  return (
    <>
      <iframe ref={launcher} hidden title="Mochira" />
      <button className="primary" onClick={launch}>
        <ExternalLink />
        {t("openApp")}
      </button>
      <a className="soft" href={direct}>
        <Download />
        {t("download")} .mochira
      </a>
      {open && (
        <Modal t={t} close={() => show(false)} title={t("openApp")}>
          <div className="stack">
            <b>
              {item.name} · v{item.version}
            </b>
            <p>{t(mobile ? "desktopOnly" : "opening")}</p>
            <div className="row wrap">
              {!mobile && (
                <button className="primary" onClick={launch}>
                  {t("again")}
                </button>
              )}
              <a className="soft" href="/download">
                {t("getApp")}
              </a>
              <a className="soft" href={direct}>
                {t("download")} .mochira
              </a>
            </div>
            <div className="row">
              <input
                className="field"
                style={{ minWidth: 0, flex: 1 }}
                readOnly
                aria-label={t("copyLink")}
                value={link}
                onFocus={(e) => e.target.select()}
              />
              <button
                className="soft"
                style={{ maxWidth: "65%" }}
                onClick={async (e) => {
                  const input = e.currentTarget.previousElementSibling as HTMLInputElement;
                  try {
                    await navigator.clipboard.writeText(link);
                    set(true);
                  } catch {
                    input.select();
                  }
                }}
              >
                <Copy />
                {t(copied ? "done" : "copyLink")}
              </button>
            </div>
          </div>
        </Modal>
      )}
    </>
  );
}

const repo = "https://github.com/dm192/Mochira";
const guide = repo + "/blob/main/apps/mochira/README.md";
const systems = [
  { key: "windows", label: "Windows", icon: MonitorDown, help: "winHelp", primary: "exe" },
  { key: "macos", label: "macOS", icon: Apple, help: "macHelp", primary: "dmg" },
  { key: "linux", label: "Linux", icon: Laptop, help: "linuxHelp", primary: "deb" },
];
type Release = {
  platform: string;
  version: string;
  arch: string;
  format: string;
  size: number;
  published: string;
  sha256: string;
  url: string;
};
type Index = { items: Release[]; stale: boolean };

export function DownloadPage({ t }: { t: T }) {
  const [index, set] = useState<Index>(),
    [choice, choose] = useState("");
  useEffect(() => {
    const ctrl = new AbortController();
    const ua = navigator.userAgent;
    choose(
      /Android|iPhone|iPad|iPod/.test(ua) ||
        (navigator.maxTouchPoints > 1 && navigator.platform === "MacIntel")
        ? ""
        : /Windows/.test(ua)
          ? "windows"
          : /Macintosh/.test(ua)
            ? "macos"
            : /Linux/.test(ua)
              ? "linux"
              : "",
    );
    call<Index>("client/releases", "GET", undefined, ctrl.signal)
      .then(set)
      .catch(() => {
        if (!ctrl.signal.aborted) set({ items: [], stale: true });
      });
    return () => ctrl.abort();
  }, []);
  const active = systems.find((s) => s.key === choice);
  const rows = (s: (typeof systems)[number]) =>
    index?.items
      .filter((x) => x.platform === s.key)
      .sort((a, b) => Number(b.format === s.primary) - Number(a.format === s.primary)) || [];
  const recommended =
    active &&
    rows(active).find(
      (x) => x.format === active.primary && (x.platform !== "macos" || x.arch === "universal"),
    );
  return (
    <div className="stack downloads">
      <section className="downloadHero">
        <div className="stack">
          <span className="badge">
            <MonitorDown size={16} />
            {t("previewApp")}
          </span>
          <h1>{t("getApp")}</h1>
          <p>{t("desktopIntro")}</p>
          {recommended ? (
            <a className="primary" href={recommended.url}>
              <Download />
              {t("download")} · {active?.label} {recommended.arch}
            </a>
          ) : (
            <a className="primary" href="#packages">
              {t("packages")} ↓
            </a>
          )}
        </div>
        <img src="/desktop.webp" alt={"Mochira · " + t("previewApp")} />
      </section>
      <div className="row spread wrap" id="packages">
        <h2>{t("packages")}</h2>
        <div className="row wrap">
          {systems.map((s) => (
            <button
              key={s.key}
              aria-pressed={s.key === choice}
              className={choice === s.key ? "primary" : "soft"}
              onClick={() => choose(s.key)}
            >
              {s.label}
            </button>
          ))}
        </div>
      </div>
      {index?.stale && <p className="warn">{t("offlineList")}</p>}
      <div className="platforms">
        {systems.map(({ icon: Icon, ...s }, i) => (
          <section className={"panel stack " + (s.key === choice ? "currentSystem" : "")} key={s.key}>
            <h2 className="row">
              <Icon />
              {s.label}
            </h2>
            {!index ? (
              t("loading")
            ) : rows(systems[i]).length ? (
              rows(systems[i]).map((x) => (
                <div className="stack package" key={x.url}>
                  <a className={x.format === s.primary ? "primary" : "soft"} href={x.url}>
                    <Download />
                    {x.arch} · {x.format.toUpperCase()}
                  </a>
                  <small>
                    v{x.version} · {(x.size / 1048576).toFixed(1)} MiB · {x.published.slice(0, 10)}
                  </small>
                  <details>
                    <summary>SHA-256</summary>
                    <code>{x.sha256}</code>
                  </details>
                </div>
              ))
            ) : (
              <>
                <small>{t("notPublished")}</small>
                <a className="soft" href={guide}>
                  {t("buildGuide")} <ArrowUpRight />
                </a>
              </>
            )}
            <div>
              <b>{t("setupHelp")}</b>
              <p>{t(s.help)}</p>
            </div>
          </section>
        ))}
      </div>
      <section className="panel stack">
        <details open>
          <summary>{t("faq")}</summary>
          <p>{t("faqText")}</p>
        </details>
        <details>
          <summary>{t("runtime")}</summary>
          <p>{t("runtimeText")}</p>
          <a className="soft" href={repo + "/blob/main/motion/requirements.txt"}>
            Python · requirements.txt <ArrowUpRight />
          </a>
        </details>
      </section>
      <div className="row wrap">
        {[
          ["GitHub Releases", repo + "/releases"],
          [t("sourceCode"), repo],
          [t("changes"), repo + "/blob/main/CHANGELOG.md"],
          [t("buildGuide"), guide],
        ].map(([name, url]) => (
          <a className="soft" key={url} href={url}>
            {name}
            <ArrowUpRight />
          </a>
        ))}
      </div>
    </div>
  );
}
