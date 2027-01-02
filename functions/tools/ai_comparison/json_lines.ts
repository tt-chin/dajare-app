import {
  closeSync,
  fsyncSync,
  openSync,
  readFileSync,
  writeSync,
} from "node:fs";

// Written to disk before returning, so a crash cannot lose the line.
export function appendJsonLine(path: string, value: unknown): void {
  const file = openSync(path, "a");
  try {
    writeSync(file, `${JSON.stringify(value)}\n`);
    fsyncSync(file);
  } finally {
    closeSync(file);
  }
}

// Throws on any damaged or half-written line.
export function readJsonLines(path: string): unknown[] {
  const text = readFileSync(path, "utf8");
  if (text === "") return [];
  if (!text.endsWith("\n")) throw new Error(`${path} 的最後一行不完整`);
  return text.slice(0, -1).split("\n").map((line, index) => {
    try {
      return JSON.parse(line) as unknown;
    } catch {
      throw new Error(`${path} 的第 ${index + 1} 行損壞`);
    }
  });
}
