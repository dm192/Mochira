import { useEffect, useRef, useState, ReactNode } from "react";
import { UploadCloud, X } from "lucide-react";
import { unzipSync, strFromU8 } from "fflate";
import { call, Manifest } from "./api";
import { T } from "./language";

export function Modal({
  t,
  close,
  children,
  title,
}: {
  t: T;
  close: () => void;
  children: ReactNode;
  title: string;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current!;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog ref={ref} onCancel={close} aria-label={title}>
      <div className="row spread">
        <h2>{title}</h2>
        <button aria-label={t("close")} onClick={close}>
          <X />
        </button>
      </div>
      {children}
    </dialog>
  );
}
export function Upload({ t, close, done }: { t: T; close: () => void; done: () => void }) {
  const [entry, set] = useState<{ file: File; m: Manifest }>(),
    [error, fail] = useState(""),
    [busy, lock] = useState(false);
  const sequence = useRef(0);
  async function choose(file?: File) {
    if (!file || busy) return;
    const id = ++sequence.current;
    set(undefined);
    fail("");
    try {
      if (!file.name.toLowerCase().endsWith(".mochira") || file.size > 50 * 1024 ** 2) throw Error();
      const raw = await file.arrayBuffer();
      if (id !== sequence.current) return;
      const z = unzipSync(new Uint8Array(raw), {
        filter: (x) => x.name === "manifest.json" && x.originalSize <= 524288,
      });
      const m = JSON.parse(strFromU8(z["manifest.json"]));
      if (
        ![m.name, m.license, m.author, m.id, m.version].every(
          (x) => typeof x === "string" && x.trim(),
        ) ||
        !["cursor", "bundle", "motion"].includes(m.type) ||
        m.formatVersion !== 1 ||
        !/^\d+\.\d+\.\d+$/.test(m.version)
      )
        throw Error();
      set({ file, m });
    } catch {
      fail("badfile");
    }
  }
  return (
    <Modal
      close={() => {
        if (!busy) close();
      }}
      title={t("upload")}
      t={t}
    >
      <form
        className="stack"
        onSubmit={async (e) => {
          e.preventDefault();
          if (!entry || busy) return;
          const form = new FormData(e.currentTarget);
          const { file, m } = entry;
          form.set("file", file);
          form.set("version", m.version);
          lock(true);
          fail("");
          try {
            await call("works", "POST", m);
            await call("works/" + m.id + "/versions", "POST", form);
            done();
          } catch (err) {
            fail((err as Error).message);
            lock(false);
          }
        }}
      >
        <label
          className="drop"
          onDragOver={(e) => e.preventDefault()}
          onDrop={(e) => {
            e.preventDefault();
            choose(e.dataTransfer.files[0]);
          }}
        >
          <UploadCloud size={34} />
          <strong>{entry?.file.name || t("drop")}</strong>
          <small>.mochira · 50 MiB</small>
          <input
            type="file"
            disabled={busy}
            accept=".mochira"
            onChange={(e) => {
              choose(e.target.files?.[0]);
              e.target.value = "";
            }}
          />
        </label>
        {entry && (
          <>
            <div>
              <h3>
                {entry.m.name} · v{entry.m.version}
              </h3>
              <p>
                {entry.m.author} · {t(entry.m.type)} · {entry.m.license}
              </p>
              <small>{entry.m.id}</small>
            </div>
            <textarea name="notes" maxLength={4000} placeholder={t("notes")} />
            <label>
              <input type="checkbox" name="permission" value="yes" required /> {t("consent")}
            </label>
          </>
        )}
        {error && <p role="alert">{t(error)}</p>}
        <button className="primary" disabled={!entry || busy}>
          {busy ? t("loading") : t("upload")}
        </button>
      </form>
    </Modal>
  );
}
