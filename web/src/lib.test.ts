import { describe, expect, it } from "vitest";
import {
  addDays,
  formatDate,
  formatMonth,
  formatRupees,
  isValidIsoDate,
  nextReadingDate,
  niceTicks,
  parseReadings,
} from "./lib";

describe("formatting", () => {
  it("formats months, dates and rupees", () => {
    expect(formatMonth("2013-11")).toBe("Nov 2013");
    expect(formatDate("2013-11-05")).toBe("5 Nov 2013");
    expect(formatDate("2013-11-05", { weekday: true, year: false })).toBe("Tue 5 Nov");
    expect(formatRupees(1157.36)).toBe("Rs 1,157");
  });
});

describe("dates", () => {
  it("validates real calendar dates only", () => {
    expect(isValidIsoDate("2024-02-29")).toBe(true);
    expect(isValidIsoDate("2023-02-29")).toBe(false);
    expect(isValidIsoDate("2024-13-01")).toBe(false);
    expect(isValidIsoDate("1/11/2024")).toBe(false);
  });

  it("adds days across month and year ends", () => {
    expect(addDays("2013-12-31", 1)).toBe("2014-01-01");
    expect(addDays("2024-03-01", -1)).toBe("2024-02-29");
  });

  it("suggests the day after the last reading, never a future day", () => {
    expect(nextReadingDate("2013-11-15", "2026-11-29")).toBe("2013-11-16");
    expect(nextReadingDate("2026-11-29", "2026-11-29")).toBe("2026-11-29");
    expect(nextReadingDate(null, "2026-11-29")).toBe("2026-11-29");
  });
});

describe("parseReadings", () => {
  it("reads several separators and skips a header and blank lines", () => {
    const { readings, errors } = parseReadings("date,kwh\n2024-11-01, 9.5\n\n2024-11-02\t8\n2024-11-03; 0");
    expect(errors).toEqual([]);
    expect(readings).toEqual([
      { date: "2024-11-01", kwh: 9.5 },
      { date: "2024-11-02", kwh: 8 },
      { date: "2024-11-03", kwh: 0 },
    ]);
  });

  it("reports each bad line with its line number", () => {
    const { readings, errors } = parseReadings("2024-11-01, -2\n2024-11-31, 4\n2024-11-02, abc\n2024-11-03\n2024-11-04, 1\n2024-11-04, 2");
    expect(readings).toEqual([{ date: "2024-11-04", kwh: 1 }]);
    expect(errors).toEqual([
      "Line 1: kWh cannot be negative.",
      'Line 2: "2024-11-31" is not a date like 2024-11-01.',
      'Line 3: "abc" is not a number.',
      'Line 4: "" is not a number.',
      "Line 6: 2024-11-04 appears twice.",
    ]);
  });
});

describe("niceTicks", () => {
  it("returns round ticks that cover the maximum", () => {
    expect(niceTicks(106.5)).toEqual([0, 50, 100, 150]);
    expect(niceTicks(9)).toEqual([0, 2.5, 5, 7.5, 10]);
    expect(niceTicks(0)).toEqual([0, 1]);
  });
});
