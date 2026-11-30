import type { Household, Tariff } from "../api";

export type PageId = "overview" | "readings" | "usage" | "appliances" | "insights";

export interface PageProps {
  household: Household;
  /** The tariff from the API (loaded once); undefined while loading or if it failed. */
  tariff: Tariff | undefined;
  /** Increases after any change, so every page reloads its data. */
  version: number;
  onDataChanged: () => void;
  navigate: (page: PageId) => void;
  /** Open the quick "log a reading" dialog. */
  openLog: () => void;
}
