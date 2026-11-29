import type { Household } from "../api";

export type PageId = "overview" | "readings" | "usage" | "appliances" | "insights";

export interface PageProps {
  household: Household;
  /** Increases after any change, so every page reloads its data. */
  version: number;
  onDataChanged: () => void;
  navigate: (page: PageId) => void;
}
