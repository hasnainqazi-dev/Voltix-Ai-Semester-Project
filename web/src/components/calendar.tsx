// A month laid out as a calendar. Recorded days are tinted by how much they used,
// forecast days are hatched, and days with no reading between recorded ones are flagged.

import type { CSSProperties } from "react";
import type { Reading } from "../api";
import { calendarWeeks, formatDate, formatNumber, parseIsoDate } from "../lib";

const WEEKDAY_HEADS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

export function MonthCalendar({ month, readings, forecast = [], missing = [], selected, onSelect, maxDate, compact = false }: {
  month: string;
  readings: Reading[];
  forecast?: Reading[];
  missing?: string[];
  selected?: string | null;
  /** When set, every day up to `maxDate` is a button. */
  onSelect?: (date: string) => void;
  maxDate?: string;
  compact?: boolean;
}) {
  const actual = new Map(readings.map((r) => [r.date, r.kwh]));
  const ahead = new Map(forecast.map((r) => [r.date, r.kwh]));
  const gaps = new Set(missing);
  const max = Math.max(...readings.map((r) => r.kwh), ...forecast.map((r) => r.kwh), 0) || 1;

  return (
    <div className={`calendar${compact ? " compact" : ""}`}>
      <div className="calendar-grid" role="grid" aria-label={`Readings for ${month}`}>
        <div role="row" className="calendar-row head">
          {WEEKDAY_HEADS.map((d) => <span key={d} role="columnheader" className="calendar-head">{compact ? d[0] : d}</span>)}
        </div>
        {calendarWeeks(month).map((week, w) => (
          <div role="row" className="calendar-row" key={w}>
            {week.map((date, d) => {
              if (!date) return <span key={d} role="gridcell" className="calendar-cell pad" />;
              const day = parseIsoDate(date).getUTCDate();
              const kwh = actual.get(date);
              const predicted = ahead.get(date);
              const isMissing = gaps.has(date);
              const kind = kwh !== undefined ? "recorded" : predicted !== undefined ? "forecast" : isMissing ? "missing" : "empty";
              const intensity = kwh !== undefined ? kwh / max : predicted !== undefined ? predicted / max : 0;
              const selectable = Boolean(onSelect) && (!maxDate || date <= maxDate);
              const describe = `${formatDate(date, { weekday: true })}: ${
                kind === "recorded" ? `${formatNumber(kwh!, 2)} kWh`
                  : kind === "forecast" ? `about ${formatNumber(predicted!, 1)} kWh forecast`
                    : kind === "missing" ? "no reading (missing)" : "no reading"}`;
              const content = (
                <>
                  <span className="calendar-day">{day}</span>
                  {!compact && (
                    <span className="calendar-value">
                      {kind === "recorded" ? formatNumber(kwh!, 1)
                        : kind === "forecast" ? `~${formatNumber(predicted!, 1)}`
                          : kind === "missing" ? "missing" : ""}
                    </span>
                  )}
                </>
              );
              const style = { "--intensity": intensity.toFixed(3) } as CSSProperties;
              return selectable ? (
                <button key={date} type="button" role="gridcell" className={`calendar-cell ${kind}`} style={style}
                  aria-label={describe} aria-selected={selected === date} title={describe}
                  onClick={() => onSelect!(date)}>
                  {content}
                </button>
              ) : (
                <span key={date} role="gridcell" className={`calendar-cell ${kind}${maxDate && date > maxDate ? " future" : ""}`}
                  style={style} aria-label={describe} title={describe}>
                  {content}
                </span>
              );
            })}
          </div>
        ))}
      </div>
      <ul className="key" aria-label="Calendar key">
        <li><span className="key-swatch recorded" aria-hidden="true" />Recorded</li>
        {forecast.length > 0 && <li><span className="key-swatch forecast" aria-hidden="true" />Forecast</li>}
        {missing.length > 0 && <li><span className="key-swatch missing" aria-hidden="true" />Missing</li>}
        <li className="key-scale"><span>Less</span><span className="key-ramp" aria-hidden="true" /><span>More</span></li>
      </ul>
    </div>
  );
}
