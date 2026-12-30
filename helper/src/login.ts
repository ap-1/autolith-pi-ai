import { createInterface } from "node:readline/promises";
import type { AuthStorage } from "@oh-my-pi/pi-ai";

export async function login(storage: AuthStorage): Promise<void> {
  const terminal = createInterface({
    input: process.stdin,
    output: process.stdout,
  });

  const cancellation = new AbortController();
  const { signal } = cancellation;

  terminal.on("SIGINT", () => cancellation.abort());
  terminal.on("close", () => cancellation.abort());

  try {
    const account = await storage.oauth.login("anthropic", {
      signal,

      onAuth({ url, instructions }) {
        console.log(`\n${url}\n`);

        if (instructions) {
          console.log(instructions);
        }
      },

      onProgress(message) {
        console.log(message);
      },

      onPrompt({ message }) {
        return terminal.question(`${message} `, { signal });
      },

      onManualCodeInput(inputSignal) {
        return terminal.question("Redirect URL or code: ", {
          signal: inputSignal ?? signal,
        });
      },
    });

    if (!account) {
      throw new Error("No login was saved.");
    }

    console.log(`\nSigned in as ${account.email ?? "an unnamed account"}.`);

    if (account.orgName) {
      console.log(`Organization: ${account.orgName}`);
    }
  } finally {
    terminal.close();
  }
}
