import { useState } from "react";
import { Install } from "./download";
import { Download, Heart, Flag, ShieldCheck, Check, Star } from "lucide-react";
import { Item, Account, title, png } from "./api";
import { Lang, T } from "./language";
import { Stage } from "./stage";

export type Actions = {
  t: T;
  lang: Lang;
  me: Account;
  save: (x: Item) => void;
  decide: (x: Item, key: string) => void;
};
export function Details({
  item: x,
  versions = [],
  actions,
  compact = false,
}: {
  item: Item;
  versions?: Item[];
  actions: Actions;
  compact?: boolean;
}) {
  const { t, lang, me, save, decide } = actions;
  const [bg, set] = useState("check");
  const preview = x.preview?.timeline ? x.preview : undefined,
    manifest = x.manifest,
    owner = x.owner === me.id,
    staff = me.staff && !owner;
  const saved = me.favorites?.includes(x.work);
  const desc =
    manifest.description?.[lang] ||
    manifest.description?.en ||
    Object.values(manifest.description || {})[0];
  return (
    <div className={compact ? "detail compact" : "detail"}>
      <div className="stack">
        {preview?.timeline && (
          <div className="panel player">
            <div className={"screen " + bg}>
              <Stage data={preview} t={t} />
            </div>
            <div className="row spread">
              <small>{t("try")}</small>
              <div className="row">
                {["light", "dark", "check"].map((b) => (
                  <button
                    key={b}
                    className={"dot " + b}
                    aria-label={t(b)}
                    title={t(b)}
                    aria-pressed={bg === b}
                    onClick={() => set(b)}
                  />
                ))}
              </div>
            </div>
          </div>
        )}
        {manifest.cursor && (
          <div className="panel">
            <h3>{t("roles")}</h3>
            <div className="roles">
              {Object.entries(manifest.cursor).map(([k, v]) => {
                const src = preview?.images[v.image || v.frames?.[0] || ""];
                return (
                  <div key={k}>
                    {src && <img width={38} src={png(src)} alt="" />}
                    <small>{k}</small>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </div>
      <div className="stack info">
        <div className="row">
          <span className="pill">{t(x.category)}</span>
          <span className={"state " + x.state}>{t(x.state)}</span>
          <small>v{x.version}</small>
        </div>
        <h1>{title(x, lang)}</h1>
        {manifest.motion && (
          <div className="row wrap">
            <span className="pill">Motion v{preview?.motion.version ?? 1}</span>
            {preview?.motion.version === 2 && <small>{t("layersSupport")}</small>}
          </div>
        )}
        <a className="by" href={"/authors/" + x.owner}>
          @{x.author}
        </a>
        {desc && <p>{desc}</p>}
        {x.reason && <p className="warn">{x.reason}</p>}
        {!!x.reports?.length && (
          <div className="warn">
            <strong>{t("reports")}</strong>
            {x.reports.map((v, i) => (
              <p key={i}>{v}</p>
            ))}
          </div>
        )}
        {x.state === "published" && (
          <small className="row counts">
            <Heart size={15} />
            {x.stars}
            <Download size={15} />
            {x.downloads}
          </small>
        )}
        {x.state === "published" && (
          <div className="row wrap">
            {!compact ? (
              <Install item={x} t={t} />
            ) : (
              <a className="primary" href={"/api/v1/versions/" + x.id + "/download"}>
                <Download />
                {t("download")}
              </a>
            )}
            <button className="soft" onClick={() => save(x)}>
              <Heart fill={saved ? "currentColor" : "none"} />
              {t(saved ? "unsave" : "save")}
            </button>
            {me.id && (
              <button aria-label={t("report")} title={t("report")} onClick={() => decide(x, "report")}>
                <Flag />
              </button>
            )}
          </div>
        )}
        {owner && ["draft", "rejected"].includes(x.state) && (
          <button className="primary" onClick={() => decide(x, "submit")}>
            <ShieldCheck />
            {t("submit")}
          </button>
        )}
        {me.staff && owner && <small>{t("own")}</small>}
        {staff && (
          <div className="row wrap">
            {(x.state === "pending"
              ? ["approve", "reject"]
              : x.state === "published"
                ? [x.featured ? "unfeature" : "feature", "remove"]
                : []
            ).map((k) => (
              <button
                key={k}
                className={k === "approve" ? "primary" : "soft"}
                onClick={() => decide(x, k)}
              >
                {k === "approve" ? <Check /> : k.includes("feature") ? <Star /> : null}
                {t(k)}
              </button>
            ))}
          </div>
        )}
        <div className="facts">
          <div className="row spread">
            <span>{t("requires")}</span>
            <strong>{manifest.minimumAppVersion || "—"}</strong>
          </div>
          <div className="row spread">
            <span>{t("license")}</span>
            <strong>{manifest.license || "—"}</strong>
          </div>
          <div className="row wrap">
            {preview?.motion.effects?.map((fx, i) => (
              <span className="pill" key={i}>
                {t(fx.type)}
              </span>
            ))}
            {manifest.tags?.map((tag) => (
              <small key={tag}>#{tag}</small>
            ))}
          </div>
        </div>
        {x.notes && (
          <div>
            <h3>{t("notes")}</h3>
            <p>{x.notes}</p>
          </div>
        )}
        {!!versions.length && (
          <details open>
            <summary>{t("versions")}</summary>
            {versions.map((v) => (
              <a
                key={v.id}
                className={"version row spread " + (v.id === x.id ? "selected" : "")}
                href={"/works/" + v.work + "?version=" + v.id}
              >
                <b>v{v.version}</b>
                <small>{v.notes || new Date(v.created).toLocaleDateString(lang)}</small>
              </a>
            ))}
          </details>
        )}
        {preview && (
          <details>
            <summary>{t("license")}</summary>
            <pre>
              {preview.license}
              {"\n"}
              {preview.credits}
            </pre>
          </details>
        )}
        <details>
          <summary>{t("tech")}</summary>
          <small>SHA-256 · {x.sha256}</small>
          <pre>
            {JSON.stringify(
              { manifest, motion: preview?.motion },
              (key, value) => (key === "samples" ? undefined : value),
              2,
            )}
          </pre>
        </details>
      </div>
    </div>
  );
}
