import {
  closeMainWindow,
  environment,
  getPreferenceValues,
  showHUD,
} from "@raycast/api";
import { moveWindows } from "swift:../swift";
import { displayNumber } from "./display-number";

export type MoveMode = "move" | "swap" | "gather" | "next" | "previous";
interface Preferences {
  relativePosition: boolean;
  scaleSize: boolean;
  keepInside: boolean;
  showNotification: boolean;
}
interface MoveResult {
  moved: number;
  failed: number;
  skipped: number;
  constrained: number;
  details: string[];
}

export async function runMove(
  mode: MoveMode,
  from?: string,
  to?: string,
): Promise<void> {
  try {
    const source = from === undefined ? 0 : displayNumber(from);
    const destination = to === undefined ? 0 : displayNumber(to);
    const preferences = getPreferenceValues<Preferences>();
    // Restores the previous application before native focused-window lookup.
    await closeMainWindow();
    const result: MoveResult = JSON.parse(
      await moveWindows(
        mode,
        source,
        destination,
        preferences.relativePosition,
        preferences.scaleSize,
        preferences.keepInside,
        environment.supportPath,
      ),
    );
    if (result.details.length) console.warn(result.details.join("\n"));
    if (
      preferences.showNotification ||
      result.failed ||
      result.skipped ||
      result.details.length
    ) {
      await showHUD(
        `${result.moved} moved · ${result.failed} failed · ${result.skipped} skipped · ${result.constrained} constrained${result.details.length ? ` · ${result.details.length} warnings (see extension logs)` : ""}`,
      );
    }
  } catch (error) {
    await showHUD(error instanceof Error ? error.message : String(error));
  }
}
