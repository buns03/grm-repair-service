import { useState } from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";

export default function ResolveDialog({ ticket, busy, error, onCancel, onSubmit }) {
  const [remark, setRemark] = useState("");
  const [localError, setLocalError] = useState("");

  function submit(e) {
    e.preventDefault();
    e.stopPropagation();
    if (!remark.trim()) {
      setLocalError("Please write how this was handled or resolved.");
      return;
    }
    setLocalError("");
    onSubmit(remark.trim());
  }

  return createPortal(
    <div className="modal-backdrop" onClick={() => !busy && onCancel()}>
      <form className="modal" onClick={(e) => e.stopPropagation()} onSubmit={submit}>
        <div className="modal-head">
          <h3>Mark as resolved</h3>
          <button type="button" className="icon-btn dark" onClick={onCancel} disabled={busy}>
            <X size={20} />
          </button>
        </div>

        <p className="muted small">
          Ticket for <strong>{ticket.name}</strong>. It will be marked resolved and will not be moved to Repairs.
        </p>

        <label>Remark: how was it handled or resolved?</label>
        <textarea
          rows={4}
          maxLength={500}
          autoFocus
          placeholder="e.g. Called the customer, modem restarted, internet is back."
          value={remark}
          onChange={(e) => setRemark(e.target.value)}
        />

        {(localError || error) && <div className="error">{localError || error}</div>}

        <div className="modal-actions">
          <button type="button" className="btn" onClick={onCancel} disabled={busy}>Cancel</button>
          <button className="btn btn-success" disabled={busy}>
            {busy ? "Saving…" : "Mark resolved"}
          </button>
        </div>
      </form>
    </div>,
    document.body
  );
}