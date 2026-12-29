"use client";
import { useEffect, useState, useRef } from "react";
import { unzipSync, strFromU8 } from "fflate";
const translations = {
  en: "Explore|Saved|My releases|Review|Upload|Search community|All|Cursors|Motion|Bundles|Report|Approve|Reject|Remove|Feature|Submit|I own or have permission to distribute this work.|Download|Sign out|Reason|Latest|Popular|No results|Press, drag and release|Refresh|More",
  "zh-CN":
    "探索|收藏|我的作品|审核|上传|搜索社区|全部|指针|动画|组合包|举报|批准|拒绝|下架|精选|提交审核|我拥有或已获得此作品的分发许可。|下载|退出|原因|最新|热门|暂无作品|按下、拖动并松开|刷新|更多",
  "zh-TW":
    "探索|收藏|我的作品|審核|上傳|搜尋社群|全部|游標|動畫|組合包|檢舉|核准|拒絕|下架|精選|提交審核|我擁有或已取得此作品的散布許可。|下載|登出|原因|最新|熱門|暫無作品|按下、拖曳並放開|重新整理|更多",
  ja: "探す|お気に入り|自分の作品|審査|アップロード|検索|すべて|カーソル|モーション|セット|報告|承認|却下|非公開|おすすめ|申請|配布の権利があります。|ダウンロード|ログアウト|理由|最新|人気|作品なし|押す・ドラッグ・離す|更新|もっと",
  ko: "탐색|즐겨찾기|내 작품|검토|업로드|검색|전체|커서|모션|세트|신고|승인|거절|내리기|추천|제출|배포 권한이 있습니다.|다운로드|로그아웃|사유|최신|인기|작품 없음|누르고 끌고 놓기|새로 고침|더 보기",
};
type Item = {
  id: number;
  owner: number;
  author: string;
  work: string;
  name: string;
  category: string;
  version: string;
  state: string;
  thumbnail: string;
  notes: string;
  reason: string;
  reports?: string[];
  sha256: string;
  preview?: any;
  stars: number;
  downloads: number;
  featured: boolean;
};
type Account = {
  name?: string;
  id?: number;
  staff?: boolean;
  favorites?: string[];
};
const api = "/api/v1/";
async function call(path: string, method = "GET", body?: any) {
  const form = body instanceof FormData;
  const r = await fetch(api + path, {
    method,
    headers: {
      "X-CSRFToken":
        document.cookie.match(/(?:^|; )csrftoken=([^;]+)/)?.[1] || "",
      ...(form ? {} : { "Content-Type": "application/json" }),
    },
    body: form ? body : JSON.stringify(body),
    cache: "no-store",
  });
  if (!r.ok) throw Error(r.status + " " + (await r.text()).slice(0, 200));
  return r.json();
}
function Stage({ data }: { data: any }) {
  const icon = useRef<HTMLDivElement>(null),
    ring = useRef<HTMLDivElement>(null);
  const current = useRef({ phase: "idle", start: 0, button: "left" });
  const item = data.manifest.cursor?.default;
  const image = data.images[item?.image || item?.frames?.[0]];
  useEffect(() => {
    let raf = 0;
    function tick(t: number) {
      const s = current.current,
        track = data.timeline[s.button][s.phase];
      let p = Math.max(0, (t - s.start) / Math.max(1, track.duration));
      if (track.loop === 0 || p < track.loop) p %= 1;
      else p = 1;
      const f = track.frames[Math.round(p * 64)];
      if (icon.current && ring.current) {
        icon.current.style.transform =
          "scale(" + f.scale + ") rotate(" + f.rotation + "deg)";
        icon.current.style.color = f.tint > 0.4 ? f.color : "#37265d";
        ring.current.style.cssText =
          "position:absolute;border:3px solid " +
          f.color +
          ";border-radius:100%;width:110px;height:110px;opacity:" +
          (s.phase === "press" ? 1 - p : 0) +
          ";transform:scale(" +
          p +
          ")";
      }
      if (p === 1 && s.phase === "press") {
        s.phase = "hold";
        s.start = t;
      }
      raf = requestAnimationFrame(tick);
    }
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [data]);
  return (
    <div
      className="stage"
      onContextMenu={(e) => e.preventDefault()}
      onPointerDown={(e) => {
        e.currentTarget.setPointerCapture(e.pointerId);
        current.current = {
          phase: "press",
          button: e.buttons === 2 ? "right" : "left",
          start: performance.now(),
        };
      }}
      onPointerMove={(e) => {
        if (e.buttons && current.current.phase !== "drag") {
          current.current.phase = "drag";
          current.current.start = performance.now();
        }
      }}
      onLostPointerCapture={() => {
        current.current.phase = "release";
        current.current.start = performance.now();
      }}
    >
      {data.motion.effects?.some((x: any) => x.type === "ripple") && (
        <div ref={ring} />
      )}
      <div className="text-6xl select-none" ref={icon}>
        {image ? (
          <img
            width="72"
            draggable={false}
            alt=""
            src={"data:image/png;base64," + image}
          />
        ) : (
          "➤"
        )}
      </div>
    </div>
  );
}
export default function Page() {
  const [lang, L] = useState("en"),
    [me, M] = useState<Account>({}),
    [demo, D] = useState(false),
    [rows, R] = useState<Item[]>([]),
    [item, I] = useState<Item>(),
    [versions, V] = useState<Item[]>([]),
    [tab, T] = useState(0),
    [filter, F] = useState(""),
    [error, E] = useState(""),
    [author, A] = useState(""),
    [offset, O] = useState(0);
  const t = translations[lang as keyof typeof translations].split("|");
  async function run(fn: () => Promise<void>) {
    try {
      E("");
      await fn();
    } catch (e) {
      E(String(e));
    }
  }
  async function reload() {
    const account = await call("me");
    M(account);
    R(
      await call(
        tab > 1
          ? "dashboard?queue=" + (tab === 3 ? "1" : "")
          : "works?" +
              filter +
              "&offset=" +
              offset +
              (tab === 1 ? "&favorites=1" : ""),
      ),
    );
  }
  useEffect(() => {
    fetch("/auth/config")
      .then((r) => r.json())
      .then((x) => D(x.demo))
      .catch((e) => E(String(e)));
    L(
      Object.keys(translations).find((x) => navigator.language.startsWith(x)) ||
        "en",
    );
  }, []);
  useEffect(() => {
    document.documentElement.lang = lang;
  }, [lang]);
  useEffect(() => {
    run(reload);
  }, [tab, filter, offset]);
  function go(n: number, f = "", name = "") {
    I(undefined);
    A(name);
    T(n);
    O(0);
    F(f);
  }
  async function open(x: Item) {
    const detail = await call("versions/" + x.id);
    V(await call("works/" + x.work + "/versions"));
    I({ ...x, ...detail });
  }
  async function upload(file: File) {
    if (file.size > 50 * 1024 * 1024) throw Error("50 MiB");
    const z = unzipSync(new Uint8Array(await file.arrayBuffer()), {
      filter: (x) => x.name === "manifest.json" && x.originalSize <= 524288,
    });
    const m = JSON.parse(strFromU8(z["manifest.json"]));
    if (!confirm(t[16])) return;
    await call("works", "POST", m);
    const form = new FormData();
    form.set("file", file);
    form.set("permission", "yes");
    form.set("version", m.version);
    await call("works/" + m.id + "/versions", "POST", form);
    go(2);
    if (tab === 2) await reload();
  }
  const saved = me.favorites?.includes(item?.work || "");
  return (
    <main>
      <header>
        <b>✦ Mochira</b>
        <select value={lang} onChange={(e) => L(e.target.value)}>
          {Object.keys(translations).map((x) => (
            <option key={x}>{x}</option>
          ))}
        </select>
        {me.name ? (
          <>
            <label>
              {t[4]}
              <input
                hidden
                type="file"
                accept=".mochira"
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file) run(() => upload(file));
                  e.target.value = "";
                }}
              />
            </label>
            <button
              onClick={() =>
                run(async () => {
                  await call("me", "POST");
                  location.assign("/");
                })
              }
            >
              {me.name} · {t[18]}
            </button>
          </>
        ) : (
          <a href="/auth/start">GitHub ↗</a>
        )}
        {demo && (
          <>
            <a href="/auth/start?demo=creator">Demo creator</a>
            <a href="/auth/start?demo=reviewer">Demo reviewer</a>
          </>
        )}
      </header>
      <h1>{author || t[tab]}</h1>
      <nav>
        {t.slice(0, me.staff ? 4 : me.name ? 3 : 1).map((s, i) => (
          <button
            key={s}
            className={i === tab ? "active" : ""}
            onClick={() => go(i)}
          >
            {s}
          </button>
        ))}
        <button onClick={() => run(reload)}>↻ {t[24]}</button>
      </nav>
      {tab < 2 && (
        <form
          key={filter}
          onSubmit={(e) => {
            e.preventDefault();
            go(
              tab,
              new URLSearchParams(
                new FormData(e.currentTarget) as any,
              ).toString(),
            );
          }}
        >
          <input
            className="grow"
            placeholder={t[5]}
            name="q"
            defaultValue={new URLSearchParams(filter).get("q") || ""}
          />
          <select
            name="category"
            defaultValue={new URLSearchParams(filter).get("category") || ""}
          >
            {["", "cursor", "motion", "bundle"].map((x, i) => (
              <option key={x} value={x}>
                {t[i + 6]}
              </option>
            ))}
          </select>
          <select
            name="sort"
            defaultValue={new URLSearchParams(filter).get("sort") || ""}
          >
            <option value="">{t[20]}</option>
            <option value="popular">{t[21]}</option>
          </select>
          <button className="active">{t[5]}</button>
        </form>
      )}
      <section className="grid sm:grid-cols-2 lg:grid-cols-3 gap-5">
        {rows.map((x) => (
          <article key={x.id}>
            <button onClick={() => run(() => open(x))}>
              {x.thumbnail ? (
                <img
                  width={80}
                  alt=""
                  src={"data:image/png;base64," + x.thumbnail}
                />
              ) : (
                <span className="text-5xl text-violet-700">
                  {x.category === "motion" ? "◎" : "➤"}
                </span>
              )}
            </button>
            <h2>
              {x.featured ? "★ " : ""}
              {x.name || x.work}
            </h2>
            <small>
              {x.category} · {x.version} · {x.state} {x.reason}
            </small>
            <footer>
              <button onClick={() => go(0, "author=" + x.owner, x.author)}>
                @{x.author}
              </button>
              {tab < 2 && (
                <small>
                  ♡ {x.stars}　↓ {x.downloads}
                </small>
              )}
            </footer>
          </article>
        ))}
      </section>
      {!rows.length && <p>{t[22]}</p>}
      {tab < 2 && (
        <footer>
          {offset > 0 && <button onClick={() => O(offset - 48)}>←</button>}
          {rows.length === 48 && (
            <button onClick={() => O(offset + 48)}>{t[25]} →</button>
          )}
        </footer>
      )}
      {item && (
        <aside>
          <button className="float-right" onClick={() => I(undefined)}>
            ✕
          </button>
          <h2>
            {item.name} · {item.version}
          </h2>
          <p>
            {item.work} / {item.state}
          </p>
          {item.preview?.timeline && (
            <>
              <Stage key={item.id} data={item.preview} />
              <small>{t[23]}</small>
              <p>{item.preview.manifest.description?.[lang]}</p>
              <details>
                <summary>Manifest / Motion / License</summary>
                <pre>
                  {JSON.stringify(
                    [item.preview.manifest, item.preview.motion],
                    null,
                    2,
                  )}
                  {"\n"}
                  {item.preview.license}
                  {"\n"}
                  {item.preview.credits}
                </pre>
              </details>
            </>
          )}
          <pre>
            {item.notes} {item.reason} {item.reports?.join("\n")}
          </pre>
          <small>SHA-256 {item.sha256}</small>
          <nav>
            {versions.map((x) => (
              <button key={x.id} onClick={() => run(() => open(x))}>
                {x.version}
              </button>
            ))}
          </nav>
          <footer>
            {item.state === "published" && (
              <>
                <a
                  className="active"
                  href={api + "versions/" + item.id + "/download"}
                >
                  {t[17]}
                </a>
                {me.name && (
                  <>
                    <button
                      onClick={() =>
                        run(async () => {
                          await call(
                            "favorites/" + item.work,
                            saved ? "DELETE" : "PUT",
                          );
                          await reload();
                        })
                      }
                    >
                      {saved ? "♥" : "♡"}
                    </button>
                    <button
                      onClick={() =>
                        run(async () => {
                          const reason = prompt(t[19]);
                          if (reason) {
                            await call("reports", "POST", {
                              version: item.id,
                              reason,
                            });
                            I(undefined);
                          }
                        })
                      }
                    >
                      {t[10]}
                    </button>
                  </>
                )}
              </>
            )}
            {item.owner === me.id &&
              ["draft", "rejected"].includes(item.state) && (
                <button
                  onClick={() =>
                    run(async () => {
                      await call("versions/" + item.id + "/submit", "POST");
                      I(undefined);
                      await reload();
                    })
                  }
                >
                  {t[15]}
                </button>
              )}
            {me.staff &&
              item.owner !== me.id &&
              ["approve", "reject", "remove", "feature"].map(
                (decision, i) =>
                  (i < 2
                    ? item.state === "pending"
                    : item.state === "published") && (
                    <button
                      key={decision}
                      onClick={() =>
                        run(async () => {
                          const reason =
                            i === 1 || i === 2 ? prompt(t[19]) : "";
                          if (reason === null) return;
                          await call(
                            "reviews/" + item.id + "/decision",
                            "POST",
                            { decision, reason },
                          );
                          I(undefined);
                          await reload();
                        })
                      }
                    >
                      {t[11 + i]}
                    </button>
                  ),
              )}
          </footer>
        </aside>
      )}
      {error && <output onClick={() => E("")}>{error} ×</output>}
    </main>
  );
}
