"use client";
import { useEffect, useState } from "react";
import {
  ArrowLeft,
  MonitorDown,
  ChevronRight,
  ChevronLeft,
  Search,
  Globe2,
  Sun,
  Moon,
  Monitor,
  UserRound,
  Heart,
  Upload,
  Compass,
  ShieldCheck,
  PackageOpen,
  CheckCircle2,
} from "lucide-react";
import { Account, call, Item, Stats } from "./api";
import { languages, Lang, translator } from "./language";
import { Details } from "./detail";
import { Upload as UploadForm, Modal } from "./dialogs";
import { DownloadPage } from "./download";
import { Dashboard } from "./dashboard";
import { Catalog, Featured } from "./catalog";

type Result = { rows: Item[]; picks?: Item[]; detail?: Item; stats?: Stats };
type Decision = { item: Item; key: string };
const modes = { light: Sun, dark: Moon, system: Monitor };

export default function Page() {
  const [lang, language] = useState<Lang>("en"),
    [mode, theme] = useState("system");
  const [route, navigate] = useState(""),
    [change, refresh] = useState(0);
  const [me, account] = useState<Account>({}),
    [demo, demos] = useState(false);
  const [result, show] = useState<Result>(),
    [error, fail] = useState(""),
    [notice, tell] = useState("");
  const [dialog, open] = useState(""),
    [decision, ask] = useState<Decision>(),
    [busy, lock] = useState(false);
  const url = new URL(route || "/", "https://local.invalid"),
    params = url.searchParams;
  const [, section, id] = url.pathname.split("/");
  const review = section === "review",
    dashboard = review || section === "studio",
    saved = section === "favorites";
  const offset = Number(params.get("offset")) || 0,
    limit = dashboard ? 100 : 48;
  const t = translator(lang);
  useEffect(() => {
    const locale = localStorage.getItem("language") || navigator.language;
    language(
      (Object.keys(languages).find((k) => locale.startsWith(k)) as Lang) ||
        (locale.startsWith("zh") ? "zh-CN" : "en"),
    );
    const preference = localStorage.getItem("theme");
    if (preference && Object.hasOwn(modes, preference)) theme(preference);
    const sync = () => navigate(location.href);
    sync();
    window.addEventListener("popstate", sync);
    fetch("/auth/config")
      .then((r) => r.json())
      .then((x) => demos(x.demo))
      .catch(() => {});
    return () => window.removeEventListener("popstate", sync);
  }, []);
  useEffect(() => {
    document.documentElement.lang = lang;
    document.documentElement.dataset.theme = mode;
  }, [lang, mode]);
  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => tell(""), 3400);
    return () => clearTimeout(timer);
  }, [notice]);
  useEffect(() => {
    if (!route) return;
    const ctrl = new AbortController();
    const get = <T,>(key: string) => call<T>(key, "GET", undefined, ctrl.signal);
    fail("");
    async function fetchPage(): Promise<Result> {
      const user = await get<Account>("me");
      if (ctrl.signal.aborted) throw Error();
      account(user);
      if (section === "download") return { rows: [] };
      if (dashboard) {
        if (!user.id || (review && !user.staff)) throw Error("denied");
        const query = new URLSearchParams({ offset: String(offset) });
        if (review) query.set("queue", "1");
        if (params.get("filter")) query.set("filter", params.get("filter")!);
        const [rows, stats] = await Promise.all([
          get<Item[]>("dashboard?" + query),
          review ? undefined : get<Stats>("dashboard/stats"),
        ]);
        return { rows, stats };
      }
      if (section === "works") {
        if (!/^[a-z0-9.-]+$/.test(id)) throw Error("missing");
        const v = params.get("version");
        const [detail, rows] = await Promise.all([
          get<Item>(v && /^[0-9]+$/.test(v) ? "versions/" + v : "works/" + id),
          get<Item[]>("works/" + id + "/versions"),
        ]);
        if (detail.work !== id || detail.state !== "published") throw Error("missing");
        return { detail, rows };
      }
      const query = new URLSearchParams();
      for (const k of ["q", "category", "sort", "offset"])
        if (params.get(k)) query.set(k, params.get(k)!);
      if (section === "authors") query.set("author", id);
      if (saved) query.set("favorites", "1");
      const rows = await get<Item[]>("works?" + query);
      const picks =
        section === "" && !query.has("category") && !query.has("q") && !offset
          ? rows.filter((x) => x.featured)
          : [];
      if (!section && !query.has("category") && !query.has("q") && !offset && rows.length === 48)
        return { rows, picks: await get<Item[]>("works?featured=1") };
      return { rows, picks };
    }
    fetchPage()
      .then((data) => {
        if (!ctrl.signal.aborted) show(data);
      })
      .catch((e) => {
        if (!ctrl.signal.aborted) fail(e.message);
      });
    return () => ctrl.abort();
  }, [route, change]);
  const reload = () => refresh((n) => n + 1);
  useEffect(() => {
    if (!dashboard || !result?.rows.some((x) => x.state === "checking")) return;
    const timer = setTimeout(reload, 3000);
    return () => clearTimeout(timer);
  }, [result, dashboard]);
  function update(changes: Record<string, string>) {
    params.delete("offset");
    for (const [k, v] of Object.entries(changes))
      if (v) params.set(k, v);
      else params.delete(k);
    history.pushState({}, "", url.pathname + url.search);
    navigate(location.href);
  }
  function close() {
    open("");
    ask(undefined);
  }
  function sign() {
    open("login");
  }
  function upload() {
    if (!me.id) sign();
    else open("upload");
  }
  async function run(task: () => Promise<void>) {
    if (busy) return;
    lock(true);
    try {
      await task();
      close();
      tell("done");
      reload();
    } catch (e) {
      tell((e as Error).message);
    } finally {
      lock(false);
    }
  }
  function save(x: Item) {
    if (!me.id) return sign();
    run(() => call("favorites/" + x.work, me.favorites?.includes(x.work) ? "DELETE" : "PUT"));
  }
  function decide(item: Item, key: string) {
    ask({ item, key });
    open("decision");
  }
  const actions = { me, t, lang, save, decide },
    filter = { params, update };
  const Mode = modes[mode as keyof typeof modes];
  const links = [
    ["", "explore", Compass],
    ["download", "getApp", MonitorDown],
    ["favorites", "saved", Heart],
    ["studio", "studio", Upload],
    ...(me.staff ? [["review", "review", ShieldCheck] as const] : []),
  ] as const;
  const loginLinks = (
    <>
      <a className="primary" href="/auth/start">
        GitHub · {t("login")}
        <ChevronRight />
      </a>
      {demo && (
        <>
          <small>{t("demo")}</small>
          <a className="soft" href="/auth/start?demo=creator">
            {t("creator")}
          </a>
          <a className="soft" href="/auth/start?demo=reviewer">
            {t("reviewer")}
          </a>
        </>
      )}
    </>
  );
  const empty = result && !result.rows.length;
  const filtered = params.get("q") || params.get("category") || offset;
  return (
    <>
      <header>
        <div className="container topbar">
          <a className="logo" href="/">
            <img src="/mochira.svg" width={37} alt="" />
            Mochira
          </a>
          <nav>
            {links.map(([path, label, Icon]) => (
              <a
                key={path}
                href={"/" + path}
                className={section === path ? "active" : ""}
                onClick={(e) => {
                  if (path && path !== "download" && !me.id) {
                    e.preventDefault();
                    sign();
                  }
                }}
              >
                <Icon />
                {t(label)}
              </a>
            ))}
          </nav>
          <form
            className="search row"
            action={saved ? "/favorites" : section === "authors" ? url.pathname : "/"}
          >
            <Search />
            <input
              key={route}
              type="search"
              name="q"
              aria-label={t("search")}
              defaultValue={params.get("q") || ""}
              placeholder={t("search")}
            />
            {["category", "sort"].map((k) =>
              params.get(k) ? <input type="hidden" key={k} name={k} value={params.get(k)!} /> : null,
            )}
          </form>
          <div className="row controls">
            <button title={t("language")} aria-label={t("language")} onClick={() => open("language")}>
              <Globe2 />
            </button>
            <button title={t("theme")} aria-label={t("theme")} onClick={() => open("theme")}>
              <Mode />
            </button>
            <button className="primary signin" onClick={() => open(me.id ? "account" : "login")}>
              <UserRound />
              {me.name || t("login")}
            </button>
          </div>
        </div>
      </header>
      <main className="container">
        {section === "download" ? (
          <DownloadPage t={t} />
        ) : error ? (
          <div className="empty">
            <h2>{t(["missing", "denied"].includes(error) ? error : "error")}</h2>
            <button className="primary" onClick={error === "denied" ? sign : reload}>
              {t(error === "denied" ? "login" : "retry")}
            </button>
          </div>
        ) : !result ? (
          <div className="skeleton" aria-live="polite">
            {t("loading")}
          </div>
        ) : result.detail ? (
          <>
            <a className="back row" href="/">
              <ArrowLeft />
              {t("explore")}
            </a>
            <Details item={result.detail} versions={result.rows} actions={actions} />
          </>
        ) : dashboard ? (
          <Dashboard
            items={result.rows}
            review={review}
            stats={result.stats}
            filter={filter}
            actions={actions}
            upload={upload}
            reload={reload}
          />
        ) : (
          <>
            {!!result.picks?.length && <Featured items={result.picks} actions={actions} />}
            <Catalog
              items={result.rows}
              actions={actions}
              filter={filter}
              heading={
                saved
                  ? t("saved")
                  : section === "authors"
                    ? "@" + (result.rows[0]?.author || id)
                    : t("discover")
              }
            />
            {empty && (
              <div className="empty">
                <PackageOpen size={40} />
                <h2>{t("empty")}</h2>
                {filtered ? (
                  <a className="soft" href={url.pathname}>
                    {t("clear")}
                  </a>
                ) : section ? (
                  <a href="/" className="soft">
                    {t("explore")}
                  </a>
                ) : (
                  <>
                    <p>{t("first")}</p>
                    <button className="primary" onClick={upload}>
                      {t("upload")}
                    </button>
                  </>
                )}
              </div>
            )}
          </>
        )}
        {result && !result.detail && !error && (
          <div className="pager row">
            {offset > 0 && (
              <button
                className="soft"
                onClick={() => update({ offset: String(Math.max(0, offset - limit)), item: "" })}
              >
                <ChevronLeft />
                {t("previous")}
              </button>
            )}
            {result.rows.length === limit && (
              <button
                className="soft"
                onClick={() => update({ offset: String(offset + limit), item: "" })}
              >
                {t("next")}
                <ChevronRight />
              </button>
            )}
          </div>
        )}
      </main>
      <footer className="container row spread">
        <span>© Mochira</span>
        <a href="/download">{t("getApp")}</a>
        <button className="row" onClick={upload}>
          <Upload />
          {t("upload")}
        </button>
      </footer>
      {dialog === "upload" ? (
        <UploadForm
          t={t}
          close={close}
          done={() => {
            close();
            if (section === "studio") {
              update({ filter: "", item: "" });
              reload();
            } else location.assign("/studio");
          }}
        />
      ) : (
        dialog && (
          <Modal
            t={t}
            title={decision ? t(decision.key) : dialog === "account" ? me.name! : t(dialog)}
            close={() => {
              if (!busy) close();
            }}
          >
            <div className="stack">
              {notice && notice !== "done" && (
                <p role="alert">{t(["missing", "denied"].includes(notice) ? notice : "error")}</p>
              )}
              {dialog === "login" && loginLinks}
              {dialog === "account" && (
                <>
                  <button className="primary" onClick={upload}>
                    {t("upload")}
                  </button>
                  <button
                    className="soft"
                    onClick={() =>
                      run(async () => {
                        await call("me", "POST");
                        location.assign("/");
                      })
                    }
                  >
                    {t("logout")}
                  </button>
                </>
              )}
              {dialog === "language" &&
                Object.entries(languages).map(([k, v]) => (
                  <button
                    key={k}
                    className="soft"
                    onClick={() => {
                      language(k as Lang);
                      localStorage.setItem("language", k);
                      close();
                    }}
                  >
                    {v}
                    {k === lang && <CheckCircle2 />}
                  </button>
                ))}
              {dialog === "theme" &&
                Object.entries(modes).map(([k, Icon]) => (
                  <button
                    className="soft"
                    key={k}
                    onClick={() => {
                      theme(k);
                      localStorage.setItem("theme", k);
                      close();
                    }}
                  >
                    <Icon />
                    {t(k)}
                    {mode === k && <CheckCircle2 />}
                  </button>
                ))}
              {decision && (
                <form
                  className="stack"
                  onSubmit={(e) => {
                    e.preventDefault();
                    const { item, key } = decision;
                    const reason = String(new FormData(e.currentTarget).get("reason") || "").trim();
                    run(() =>
                      key === "report"
                        ? call("reports", "POST", { version: item.id, reason })
                        : key === "submit"
                          ? call("versions/" + item.id + "/submit", "POST")
                          : call("reviews/" + item.id + "/decision", "POST", {
                              decision: key === "unfeature" ? "feature" : key,
                              reason,
                            }),
                    );
                  }}
                >
                  <strong>
                    {decision.item.name} · v{decision.item.version}
                  </strong>
                  {["report", "reject", "remove"].includes(decision.key) && (
                    <textarea placeholder={t("reason")} required name="reason" maxLength={2000} />
                  )}
                  <button className="primary" disabled={busy}>
                    {t("confirm")}
                  </button>
                </form>
              )}
            </div>
          </Modal>
        )
      )}
      {notice && !dialog && (
        <div className="toast" role="status">
          {t(["done", "missing", "denied"].includes(notice) ? notice : "error")}
        </div>
      )}
    </>
  );
}
