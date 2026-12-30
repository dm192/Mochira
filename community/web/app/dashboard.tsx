import { useEffect, useState } from "react";
import { RefreshCw, Upload, ChevronRight } from "lucide-react";
import { call, Item, Stats, title } from "./api";
import { Actions, Details } from "./detail";
import { Filter } from "./catalog";
import { Pointer } from "./stage";

export function Dashboard({
  items,
  actions,
  filter,
  stats,
  review,
  upload,
  reload,
}: {
  items: Item[];
  actions: Actions;
  filter: Filter;
  stats?: Stats;
  review: boolean;
  upload: () => void;
  reload: () => void;
}) {
  const { t, lang } = actions,
    { params, update } = filter;
  const current = items.find((x) => x.id === Number(params.get("item"))) || items[0];
  const [selected, set] = useState<Item>(),
    [error, fail] = useState(false);
  useEffect(() => {
    const ctrl = new AbortController();
    fail(false);
    set(undefined);
    if (current)
      call<Item>("versions/" + current.id, "GET", undefined, ctrl.signal)
        .then((x) => set({ ...current, ...x }))
        .catch(() => {
          if (!ctrl.signal.aborted) fail(true);
        });
    return () => ctrl.abort();
  }, [current]);
  return (
    <>
      <div className="row spread wrap">
        <h1>{t(review ? "review" : "studio")}</h1>
        <div className="row">
          <button className="soft" onClick={reload} aria-label={t("reset")}>
            <RefreshCw />
          </button>
          {!review && (
            <button className="primary" onClick={upload}>
              <Upload />
              {t("upload")}
            </button>
          )}
        </div>
      </div>
      {stats && !review && (
        <div className="stats">
          {Object.entries(stats).map(([k, v]) => (
            <div className="panel" key={k}>
              <small>{t(k === "stars" ? "save" : k === "downloads" ? "download" : k)}</small>
              <h2>{v}</h2>
            </div>
          ))}
        </div>
      )}
      <div className="workbench">
        <aside>
          <select
            className="field"
            value={params.get("filter") || "all"}
            onChange={(e) =>
              update({ filter: e.target.value === "all" ? "" : e.target.value, item: "" })
            }
          >
            {(review
              ? ["all", "pending", "reports"]
              : ["all", "checking", "draft", "pending", "published", "rejected", "invalid", "removed"]
            ).map((k) => (
              <option key={k} value={k}>
                {t(k)}
              </option>
            ))}
          </select>
          {items.map((x) => (
            <button
              className={"entry " + (x === current ? "current" : "")}
              key={x.id}
              onClick={() => update({ item: String(x.id), offset: params.get("offset") || "" })}
            >
              <span className="mini">
                <Pointer image={x.thumbnail} />
              </span>
              <span className="entrytext">
                <b>{title(x, lang)}</b>
                <small>
                  v{x.version} · {t(x.state)}
                  {review ? " · @" + x.author : ""}
                </small>
              </span>
              <ChevronRight />
            </button>
          ))}
        </aside>
        <div className="panel">
          {error ? (
            <p role="alert">{t("error")}</p>
          ) : !current ? (
            <h3>{t("empty")}</h3>
          ) : selected ? (
            <Details key={selected.id} item={selected} compact actions={actions} />
          ) : (
            t("loading")
          )}
        </div>
      </div>
    </>
  );
}
