import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { heatLevel } from "../lib";
import { Icon, type IconName } from "./icons";

// ---------------------------------------------------------------- layout

export function Panel({ label, title, action, children, className = "", id }: {
  /** Small mono caption above the title, e.g. "Month end". */
  label?: string;
  title?: ReactNode;
  action?: ReactNode;
  children: ReactNode;
  className?: string;
  id?: string;
}) {
  return (
    <section className={`panel ${className}`} id={id} aria-label={typeof title === "string" ? title : label}>
      {(label || title || action) && (
        <header className="panel-head">
          <div>
            {label && <span className="label">{label}</span>}
            {title && <h2>{title}</h2>}
          </div>
          {action && <div className="panel-action">{action}</div>}
        </header>
      )}
      {children}
    </section>
  );
}

export function PageHeader({ eyebrow, title, subtitle, action }: {
  eyebrow?: ReactNode;
  title: string;
  subtitle?: ReactNode;
  action?: ReactNode;
}) {
  return (
    <header className="page-head">
      <div className="page-head-text">
        {eyebrow && <span className="label">{eyebrow}</span>}
        <h1>{title}</h1>
        {subtitle && <p>{subtitle}</p>}
      </div>
      {action && <div className="page-head-action">{action}</div>}
    </header>
  );
}

/** A row of figures separated by hairlines, like the totals strip of a printed bill. */
export function Ledger({ children, className = "" }: { children: ReactNode; className?: string }) {
  return <dl className={`ledger ${className}`}>{children}</dl>;
}

export function Stat({ label, value, detail }: { label: string; value: ReactNode; detail?: ReactNode }) {
  return (
    <div className="stat">
      <dt className="label">{label}</dt>
      <dd className="stat-value">{value}</dd>
      {detail && <dd className="stat-detail">{detail}</dd>}
    </div>
  );
}

// ---------------------------------------------------------------- figures

/**
 * A number shown like the register of an electricity meter: one window per digit and the
 * decimal digit in red, as on a real meter.
 */
export function Odometer({ value, whole = 5 }: { value: number; whole?: number }) {
  const rounded = Math.max(0, Math.round(value * 10) / 10);
  const [integer = "0", decimal = "0"] = rounded.toFixed(1).split(".");
  const digits = integer.padStart(whole, "0").split("");
  return (
    <span className="odometer-wrap">
      <span className="odometer" role="img" aria-label={`${rounded} kWh`}>
        {digits.map((d, i) => (
          <span key={i} className={`odometer-digit${i < whole - integer.length ? " lead" : ""}`}>{d}</span>
        ))}
        <span className="odometer-digit decimal">{decimal}</span>
      </span>
      <span className="odometer-unit" aria-hidden="true">kWh</span>
    </span>
  );
}

/** A slab number with its place on the heat scale, as a small chip. */
export function SlabChip({ slab, count, children }: { slab: number; count: number; children?: ReactNode }) {
  return (
    <span className="slab-chip" data-heat={heatLevel(slab, count)}>
      <span className="slab-chip-swatch" aria-hidden="true" />
      {children ?? `Slab ${slab}`}
    </span>
  );
}

// ---------------------------------------------------------------- messages

type Tone = "info" | "warning" | "critical" | "good";

const TONE_ICON: Record<Tone, IconName> = { info: "info", warning: "alert", critical: "alert", good: "check" };

/** A short message with an icon and optional title, so the tone never relies on colour alone. */
export function Notice({ tone = "info", title, children, className = "" }: {
  tone?: Tone;
  title?: ReactNode;
  children?: ReactNode;
  className?: string;
}) {
  return (
    <div className={`notice notice-${tone} ${className}`} role={tone === "critical" ? "alert" : "status"}>
      <Icon name={TONE_ICON[tone]} size={16} />
      <div className="notice-body">
        {title && <strong>{title}</strong>}
        {children && <div>{children}</div>}
      </div>
    </div>
  );
}

export function Loading({ label = "Loading", lines = 3, block = false }: { label?: string; lines?: number; block?: boolean }) {
  return (
    <div className={`loading${block ? " block" : ""}`} role="status" aria-live="polite">
      {Array.from({ length: lines }, (_, i) => <span key={i} className="skeleton" style={{ width: `${92 - i * 18}%` }} />)}
      <span className="visually-hidden">{label}…</span>
    </div>
  );
}

export function ErrorMessage({ error, onRetry }: { error: string; onRetry?: () => void }) {
  return (
    <Notice tone="critical">
      {error}
      {onRetry && (
        <button type="button" className="text-button" onClick={onRetry}>Try again</button>
      )}
    </Notice>
  );
}

export function EmptyState({ title, children, action, icon = "calendar" }: {
  title: string;
  children: ReactNode;
  action?: ReactNode;
  icon?: IconName;
}) {
  return (
    <div className="empty">
      <span className="empty-icon"><Icon name={icon} size={22} /></span>
      <h2>{title}</h2>
      <p>{children}</p>
      {action}
    </div>
  );
}

// ---------------------------------------------------------------- inputs

export function Field({ label, hint, children, className = "" }: {
  label: string;
  hint?: ReactNode;
  children: ReactNode;
  className?: string;
}) {
  return (
    <label className={`field ${className}`}>
      <span className="field-label">{label}</span>
      {children}
      {hint && <span className="field-hint">{hint}</span>}
    </label>
  );
}

/** Radio buttons that look like a segmented switch. */
export function Segmented<T extends string>({ label, value, options, onChange, size = "md" }: {
  label: string;
  value: T;
  options: { value: T; label: ReactNode; title?: string }[];
  onChange: (value: T) => void;
  size?: "sm" | "md";
}) {
  return (
    <div className={`segmented ${size}`} role="radiogroup" aria-label={label}>
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          role="radio"
          aria-checked={option.value === value}
          title={option.title}
          onClick={() => onChange(option.value)}
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

// ---------------------------------------------------------------- dialog

/** A native modal <dialog>: focus is trapped, Escape closes it and the page behind is inert. */
export function Dialog({ open, onClose, title, children }: {
  open: boolean;
  onClose: () => void;
  title: string;
  children: ReactNode;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    if (open && !dialog.open) dialog.showModal();
    if (!open && dialog.open) dialog.close();
  }, [open]);

  return (
    <dialog
      ref={ref}
      className="dialog"
      aria-label={title}
      onClose={onClose}
      onClick={(event) => { if (event.target === ref.current) onClose(); }}
    >
      {open && (
        <div className="dialog-inner">
          <header className="dialog-head">
            <h2>{title}</h2>
            <button type="button" className="icon-button" onClick={onClose} aria-label="Close">
              <Icon name="close" />
            </button>
          </header>
          {children}
        </div>
      )}
    </dialog>
  );
}

// ---------------------------------------------------------------- toasts

interface Toast {
  id: number;
  text: ReactNode;
  tone: "good" | "critical" | "info";
  action?: { label: string; run: () => void };
}

const ToastContext = createContext<(toast: Omit<Toast, "id">) => void>(() => {});

export const useToast = () => useContext(ToastContext);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([]);
  const nextId = useRef(1);

  const dismiss = useCallback((id: number) => setToasts((list) => list.filter((t) => t.id !== id)), []);

  const show = useCallback((toast: Omit<Toast, "id">) => {
    const id = nextId.current++;
    setToasts((list) => [...list.slice(-2), { ...toast, id }]);
    window.setTimeout(() => dismiss(id), toast.action ? 7000 : 4000);
  }, [dismiss]);

  return (
    <ToastContext.Provider value={show}>
      {children}
      <div className="toasts" aria-live="polite" aria-atomic="false">
        {toasts.map((toast) => (
          <div key={toast.id} className={`toast toast-${toast.tone}`} role="status">
            <Icon name={toast.tone === "critical" ? "alert" : toast.tone === "good" ? "check" : "info"} size={16} />
            <span className="toast-text">{toast.text}</span>
            {toast.action && (
              <button type="button" className="toast-action" onClick={() => { toast.action!.run(); dismiss(toast.id); }}>
                {toast.action.label}
              </button>
            )}
            <button type="button" className="icon-button small" aria-label="Dismiss" onClick={() => dismiss(toast.id)}>
              <Icon name="close" size={14} />
            </button>
          </div>
        ))}
      </div>
    </ToastContext.Provider>
  );
}

export const errorText = (error: unknown) => (error instanceof Error ? error.message : String(error));
