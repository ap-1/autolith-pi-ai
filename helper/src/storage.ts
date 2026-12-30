import { mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { AuthStorage } from "@oh-my-pi/pi-ai";

export async function openStorage(): Promise<AuthStorage> {
  const stateHome = process.env.XDG_STATE_HOME || join(homedir(), ".local/state");
  const directory = join(stateHome, "autolith");

  mkdirSync(directory, { recursive: true, mode: 0o700 });

  const storage = await AuthStorage.create(join(directory, "pi-anthropic-auth.db"));
  await storage.credentials.reload();

  return storage;
}
