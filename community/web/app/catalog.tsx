import { useState } from "react";
import {
  ArrowRight,
  ArrowDownWideNarrow,
  ChevronLeft,
  ChevronRight,
  Heart,
  Download,
  Sparkles,
  MousePointer2,
  Layers3,
  Grid2X2,
  Orbit,
  Mouse,
} from "lucide-react";
import { Item, title } from "./api";
import { TilePreview } from "./stage";
import { Actions } from "./detail";

export function Featured({ items, actions }: { items: Item[]; actions: Actions }) {
  const [index, set] = useState(0);
  const x = items[index % items.length],
    { lang, t } = actions;
  const desc = x.manifest.description?.[lang] || x.manifest.description?.en;
  return (
    <section className="hero">
      <div className="heroCopy">
        <span className="pick">
          <Sparkles size={16} fill="currentColor" /> {t("featured")}
        </span>
        <h1>{title(x, lang)}</h1>
        {desc && <p>{desc}</p>}
        <div className="row">
          <a className="primary" href={"/works/" + x.work}>
            {t("details")}
            <ArrowRight />
          </a>
          <a href={"/authors/" + x.owner} className="by">
            <Avatar name={x.author} />
            {x.author}
          </a>
        </div>
      </div>
      <div className="live">
        <div className="orbit" />
        <div className="orbit inner" />
        <i className="shard s1" />
        <i className="shard s2" />
        <i className="shard s3" />
        <i className="shard s4" />
        <TilePreview key={x.id} item={x} t={t} hero />
        <small className="hint">
          <Mouse size={14} />
          {t("try")}
        </small>
      </div>
      {items.length > 1 && (
        <div className="slides row">
          <button
            aria-label={t("previous")}
            onClick={() => set((index + items.length - 1) % items.length)}
          >
            <ChevronLeft />
          </button>
          <span>
            {(index % items.length) + 1} / {items.length}
          </span>
          <button aria-label={t("next")} onClick={() => set((index + 1) % items.length)}>
            <ChevronRight />
          </button>
        </div>
      )}
    </section>
  );
}
function Avatar({ name }: { name: string }) {
  return <span className={"avatar tone" + (name.codePointAt(0) % 6)}>{Array.from(name)[0]}</span>;
}
export type Filter = { params: URLSearchParams; update: (changes: Record<string, string>) => void };
export function Catalog({
  items,
  actions,
  filter,
  heading,
}: {
  items: Item[];
  actions: Actions;
  filter: Filter;
  heading: string;
}) {
  const { me, t, lang, save } = actions,
    { params, update } = filter;
  const kinds = ["all", "cursor", "motion", "bundle"];
  const icons = [Grid2X2, MousePointer2, Orbit, Layers3];
  return (
    <>
      <div className="toolbar">
        <h2>{heading}</h2>
        <div className="tabs">
          {kinds.map((key, i) => {
            const Icon = icons[i];
            return (
              <button
                key={key}
                className={(params.get("category") || "all") === key ? "chosen" : ""}
                onClick={() => update({ category: i ? key : "" })}
              >
                <Icon />
                {t(key)}
              </button>
            );
          })}
        </div>
        <label className="sort">
          <ArrowDownWideNarrow />
          <select
            aria-label={t("popular")}
            value={params.get("sort") || "latest"}
            onChange={(e) => update({ sort: e.target.value })}
          >
            {["latest", "popular", "favorites"].map((k) => (
              <option key={k} value={k}>
                {t(k)}
              </option>
            ))}
          </select>
        </label>
      </div>
      <div className="gridWorks">
        {items.map((x, i) => {
          const saved = me.favorites?.includes(x.work),
            name = title(x, lang);
          const Kind = icons[kinds.indexOf(x.category)] || Orbit;
          return (
            <article key={x.id}>
              <div className={"picture tone" + (i % 6)}>
                <TilePreview item={x} t={t} />
                <small className="badge">
                  <Kind size={13} />
                  {t(x.category)}
                </small>
                <button
                  className={"like " + (saved ? "liked" : "")}
                  aria-label={t(saved ? "unsave" : "save")}
                  onClick={() => save(x)}
                >
                  <Heart size={17} fill={saved ? "currentColor" : "none"} />
                </button>
              </div>
              <div className="meta">
                <a className="name" href={"/works/" + x.work}>
                  {name}
                </a>
                <div className="row spread">
                  <a className="by" href={"/authors/" + x.owner}>
                    <Avatar name={x.author} />
                    {x.author}
                  </a>
                  <small className="row counts">
                    <Heart size={14} />
                    {x.stars}
                    <Download size={14} />
                    {x.downloads}
                  </small>
                </div>
              </div>
            </article>
          );
        })}
      </div>
    </>
  );
}
