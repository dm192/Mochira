export type Role = { image?: string; frames?: string[]; period?: number };
export type Manifest = {
  motion?: string;
  id: string;
  name: string;
  names?: Record<string, string>;
  description?: Record<string, string>;
  cursor?: Record<string, Role>;
  tags?: string[];
  minimumAppVersion: string;
  author: string;
  license: string;
  type: string;
  version: string;
};
type Frame = {
  scale: number;
  rotation: number;
  opacity: number;
  color: string;
  tint: number;
  x: number;
  y: number;
  radius: number;
  width: number;
  frame: number;
};
type Effect = {
  trigger?: string;
  delay?: number;
  duration?: number;
  samples?: Frame[];
  buttons?: string[];
  type: string;
  color?: string;
  seed?: number;
  count?: number;
  length?: number;
  textures?: string[];
  radius?: number;
  width?: number;
};
export type Preview = {
  manifest: Manifest;
  images: Record<string, string>;
  license: string;
  credits: string;
  motion: {
    version?: number;
    cursorIndex?: number;
    effects?: Effect[];
    color?: string;
    buttons?: string[];
  };
  timeline: Record<string, Record<string, { duration: number; loop: number; frames: Frame[] }>>;
};
export type Item = {
  id: number;
  owner: number;
  author: string;
  work: string;
  name: string;
  category: string;
  version: string;
  state: string;
  thumbnail?: string;
  notes: string;
  reason?: string;
  reports?: string[];
  sha256: string;
  manifest: Manifest;
  preview?: Preview;
  stars: number;
  downloads: number;
  featured: boolean;
  created: string;
  effects?: string[];
  accent?: string;
};
export type Account = { name?: string; id?: number; staff?: boolean; favorites?: string[] };
export type Stats = { works: number; pending: number; downloads: number; stars: number };
export const png = (data: string) => "data:image/png;base64," + data;
export const title = (item: Item, lang: string) =>
  item.manifest?.names?.[lang] || item.name || item.work;
export async function call<T>(
  path: string,
  method = "GET",
  body?: unknown,
  signal?: AbortSignal,
): Promise<T> {
  const form = body instanceof FormData;
  const res = await fetch("/api/v1/" + path, {
    method,
    signal,
    cache: "no-store",
    headers: {
      "X-CSRFToken": document.cookie.match(/(?:^|; )csrftoken=([^;]+)/)?.[1] || "",
      ...(form ? {} : { "Content-Type": "application/json" }),
    },
    body: form ? body : JSON.stringify(body),
  });
  if (!res.ok) throw Error(res.status === 404 ? "missing" : res.status === 403 ? "denied" : "error");
  return res.json();
}
