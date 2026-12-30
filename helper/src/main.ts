import { once } from "node:events";
import { setTransports } from "@oh-my-pi/pi-utils/logger";
import { startGateway } from "./gateway.ts";
import { login } from "./login.ts";
import { listModels } from "./models.ts";
import { openStorage } from "./storage.ts";

async function serve(): Promise<void> {
  const gateway = startGateway(await openStorage());

  console.log(JSON.stringify({ url: gateway.url, token: gateway.token }));

  // Autolith holds stdin open, so it ends when Autolith exits.
  process.stdin.resume();
  await once(process.stdin, "end");

  await gateway.close();
}

async function run(command: string | undefined): Promise<void> {
  switch (command) {
    case "login":
      return login(await openStorage());

    case "models":
      console.log(JSON.stringify(listModels()));
      return;

    case "serve":
      return serve();

    default:
      throw new Error("Usage: autolith-pi-ai <login|models|serve>");
  }
}

setTransports({ file: false, console: false });

try {
  await run(process.argv[2]);
  process.exit(0);
} catch (error) {
  console.error(error instanceof Error ? error.message : error);
  process.exit(1);
}
