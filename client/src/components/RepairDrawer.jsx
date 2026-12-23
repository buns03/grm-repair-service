import { useEffect, useRef, useState } from "react";
import {
  addDoc,
  collection,
  deleteField,
  doc,
  onSnapshot,
  orderBy,
  query,
  serverTimestamp,
  updateDoc,
} from "firebase/firestore";
import { X, Send, ImagePlus, Smile, Reply, Undo2, Ghost } from "lucide-react";
import { db } from "../firebase";
import { useAuth } from "../context/AuthContext";
import { useDialog } from "./Dialog";
import {
  STATUS,
  formatDate,
  formatDateTime,
  formatDuration,
  fromInputDate,
  toInputDate,
} from "../utils/format";
import { setSchedule } from "../utils/repairActions";
import RepairActions from "./RepairActions";
import DeleteRepairButton from "./DeleteRepairButton";
import { formatMaterials } from "../utils/materials";
import { compressImage } from "../utils/imageCompress";
import ImageLightbox from "./ImageLightbox";

const toDate = (t) => t?.toDate?.() ?? null;

const REACTIONS = [
  { key: "like", emoji: "👍", label: "Like" },
  { key: "heart", emoji: "❤️", label: "Heart" },
  { key: "haha", emoji: "😂", label: "Haha" },
  { key: "angry", emoji: "😡", label: "Angry" },
  { key: "sad", emoji: "😢", label: "Sad" },
];

export default function RepairDrawer({ repair, onClose }) {
  const { profile } = useAuth();
  const { confirm } = useDialog();
  const [comments, setComments] = useState([]);
  const [attempts, setAttempts] = useState([]);
  const [text, setText] = useState("");
  const [sched, setSched] = useState(toInputDate(repair.scheduledFor));
  const [schedMsg, setSchedMsg] = useState("");
  const endRef = useRef(null);
  const fileRef = useRef(null);
  const inputRef = useRef(null);
  const [image, setImage] = useState(null); // compressed data URL waiting to be sent
  const [imgError, setImgError] = useState("");
  const [viewer, setViewer] = useState(null); // image being enlarged
  const [sending, setSending] = useState(false);
  const [replyingTo, setReplyingTo] = useState(null); // comment being replied to
  const [picker, setPicker] = useState(null); // { id, top, left } of the open reaction picker
  const [names, setNames] = useState({}); // user id -> name
  const [reactView, setReactView] = useState(null); // comment id whose reactions are being viewed
  const swipe = useRef(null);

  const schedKey = repair.scheduledFor ? repair.scheduledFor.getTime() : null;
  useEffect(() => {
    setSched(toInputDate(repair.scheduledFor));
  }, [schedKey]); // eslint-disable-line

  useEffect(() => {
    const q = query(
      collection(db, "repairs", repair.id, "comments"),
      orderBy("createdAt", "asc"),
    );
    return onSnapshot(q, (snap) => {
      setComments(
        snap.docs.map((d) => {
          const x = d.data({ serverTimestamps: "estimate" });
          return { id: d.id, ...x, createdAt: toDate(x.createdAt) };
        }),
      );
    });
  }, [repair.id]);

  useEffect(() => {
    const q = query(
      collection(db, "repairs", repair.id, "attempts"),
      orderBy("finishedAt", "asc"),
    );
    return onSnapshot(q, (snap) => {
      setAttempts(
        snap.docs.map((d) => {
          const x = d.data({ serverTimestamps: "estimate" });
          return {
            id: d.id,
            ...x,
            takenAt: toDate(x.takenAt),
            finishedAt: toDate(x.finishedAt),
          };
        }),
      );
    });
  }, [repair.id]);

  useEffect(() => {
    return onSnapshot(collection(db, "users"), (snap) => {
      const m = {};
      snap.docs.forEach((d) => {
        m[d.id] = d.data().name;
      });
      setNames(m);
    });
  }, []);

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [comments.length]);

  async function pickImage(e) {
    const file = e.target.files?.[0];
    e.target.value = ""; // lets the same photo be picked again
    if (!file) return;
    setImgError("");
    try {
      setImage(await compressImage(file));
    } catch (err) {
      setImgError(err.message);
    }
  }

  async function send(e) {
    e.preventDefault();
    const t = text.trim();
    if ((!t && !image) || sending) return;
    const img = image;
    const reply = replyingTo;
    setSending(true);
    setText("");
    setImage(null);
    setReplyingTo(null);
    setImgError("");
    try {
      await addDoc(collection(db, "repairs", repair.id, "comments"), {
        text: t,
        image: img || null,
        replyTo: reply
          ? {
              id: reply.id,
              authorName: reply.authorName || "",
              text: (reply.text || "").slice(0, 120),
              hasImage: !!reply.image,
            }
          : null,
        authorId: profile.id,
        authorName: profile.name,
        authorRole: profile.role,
        createdAt: serverTimestamp(),
      });
    } catch (err) {
      console.error(err);
      setText(t);
      setImage(img);
      setReplyingTo(reply);
      setImgError("Could not send. Check your connection and try again.");
    } finally {
      setSending(false);
    }
  }

  // add, change or remove my reaction on a message
  async function react(c, type) {
    setPicker(null);
    const mineType = c.reactions?.[profile.id];
    try {
      await updateDoc(doc(db, "repairs", repair.id, "comments", c.id), {
        [`reactions.${profile.id}`]: mineType === type ? deleteField() : type,
      });
    } catch (err) {
      console.error(err);
    }
  }

  // unsend my message for everyone
  async function unsend(c) {
    const ok = await confirm({
      title: "Unsend this message?",
      message:
        "It will be removed for everyone and replaced with “This message was unsent.”",
      confirmText: "Unsend",
      tone: "danger",
    });
    if (!ok) return;
    if (replyingTo?.id === c.id) setReplyingTo(null);
    try {
      await updateDoc(doc(db, "repairs", repair.id, "comments", c.id), {
        unsent: true,
        unsentAt: serverTimestamp(),
        text: "",
        image: null,
        replyTo: null,
        reactions: deleteField(),
      });
    } catch (err) {
      console.error(err);
    }
  }

  // open the reaction picker right above the button that was clicked
  function openPicker(e, c) {
    if (picker?.id === c.id) {
      setPicker(null);
      return;
    }
    const r = e.currentTarget.getBoundingClientRect();
    const W = 220; // picker width
    const H = 50; // picker height
    const left = Math.max(
      8,
      Math.min(r.left + r.width / 2 - W / 2, window.innerWidth - W - 8),
    );
    const top = r.top - H - 6 >= 8 ? r.top - H - 6 : r.bottom + 6;
    setPicker({ id: c.id, top, left });
  }

  // swipe to reply: others' messages swipe right, your own messages swipe left
  function swipeStart(e) {
    const t = e.touches[0];
    swipe.current = { x: t.clientX, y: t.clientY, pull: 0, locked: false };
  }

  function swipeMove(e, mine) {
    const s = swipe.current;
    if (!s) return;
    const t = e.touches[0];
    const dx = t.clientX - s.x;
    const dy = t.clientY - s.y;
    if (!s.locked) {
      if (Math.abs(dy) > 10 && Math.abs(dy) > Math.abs(dx)) {
        swipe.current = null; // it's a normal scroll
        return;
      }
      if (Math.abs(dx) > 10 && Math.abs(dx) > Math.abs(dy)) s.locked = true;
      else return;
    }
    const dir = mine ? -1 : 1;
    s.pull = Math.max(0, Math.min(70, dx * dir));
    e.currentTarget.style.transform = `translateX(${s.pull * dir}px)`;
  }

  function swipeEnd(e, c) {
    const s = swipe.current;
    swipe.current = null;
    const el = e.currentTarget;
    el.style.transition = "transform .15s";
    el.style.transform = "";
    setTimeout(() => {
      el.style.transition = "";
    }, 170);
    if (s && s.pull >= 55) startReply(c);
  }

  function startReply(c) {
    setPicker(null);
    setReplyingTo(c);
    inputRef.current?.focus();
  }

  function jumpTo(id) {
    const el = document.getElementById(`c-${id}`);
    if (!el) return;
    el.scrollIntoView({ behavior: "smooth", block: "center" });
    el.classList.add("flash");
    setTimeout(() => el.classList.remove("flash"), 1300);
  }

  async function saveSchedule(clear) {
    setSchedMsg("");
    const remove = clear || !sched;
    try {
      await setSchedule(repair.id, remove ? null : fromInputDate(sched));
      setSchedMsg(remove ? "Schedule cleared." : "Schedule saved.");
    } catch (err) {
      console.error(err);
      setSchedMsg("Could not update the schedule.");
    }
  }

  const viewed = reactView ? comments.find((x) => x.id === reactView) : null;
  const viewList =
    viewed && !viewed.unsent
      ? Object.entries(viewed.reactions || {})
          .map(([uid, type]) => ({
            uid,
            type,
            me: uid === profile.id,
            name: uid === profile.id ? "You" : names[uid] || "Someone",
            emoji: REACTIONS.find((r) => r.key === type)?.emoji || "",
          }))
          .sort((a, b) => Number(b.me) - Number(a.me))
      : [];

  const st = STATUS[repair.status];

  return (
    <div className="drawer-backdrop" onClick={onClose}>
      <aside className="drawer" onClick={(e) => e.stopPropagation()}>
        <div className="drawer-head">
          <div>
            <h3>{repair.name}</h3>
            <span className={`badge ${st?.cls}`} style={{ marginTop: 6 }}>
              {st?.label}
            </span>
          </div>
          <button className="icon-btn" onClick={onClose}>
            <X size={22} />
          </button>
        </div>

        <div className="drawer-body" onScroll={() => picker && setPicker(null)}>
          <div className="card detail-grid">
            <Row k="Account number" v={repair.accountNumber} />
            <Row k="Phone" v={repair.phone} />
            <Row k="Address" v={repair.address} />
            <Row k="Concern" v={repair.concern} />
            <Row
              k="Added by"
              v={`${repair.createdByName} · ${formatDateTime(repair.createdAt)}`}
            />
            <Row
              k="Taken by"
              v={
                repair.takenByName
                  ? `${repair.takenByName} · ${formatDateTime(repair.takenAt)}`
                  : "Not yet taken"
              }
            />
            <Row
              k="Helper"
              v={
                repair.helperName ||
                (repair.status === "in_progress" && repair.helpRequested
                  ? "Help requested, nobody yet"
                  : "—")
              }
            />
            {repair.status === "pending" && repair.scheduledFor && (
              <Row k="Scheduled for" v={formatDate(repair.scheduledFor)} />
            )}
            {repair.failedAttempts > 0 && (
              <Row k="Failed attempts" v={String(repair.failedAttempts)} />
            )}
            {repair.completedAt && (
              <Row k="Finished" v={formatDateTime(repair.completedAt)} />
            )}
            {formatMaterials(repair.materials) && (
              <Row k="Materials used" v={formatMaterials(repair.materials)} />
            )}
          </div>

          <RepairActions r={repair} />
          <DeleteRepairButton r={repair} onDeleted={onClose} />

          {profile.role !== "technician" && repair.status === "pending" && (
            <p className="muted small">
              {repair.scheduledFor
                ? `Scheduled for ${formatDate(repair.scheduledFor)}. `
                : ""}
              Waiting for a technician to take this repair.
            </p>
          )}

          {profile.role === "admin" && repair.status === "pending" && (
            <div className="card">
              <label style={{ marginTop: 0 }}>Schedule</label>
              <div className="schedule-row">
                <input
                  type="date"
                  value={sched}
                  onChange={(e) => setSched(e.target.value)}
                />
                <button
                  className="btn btn-primary btn-sm"
                  onClick={() => saveSchedule(false)}
                >
                  Save
                </button>
                <button
                  className="btn btn-sm"
                  onClick={() => saveSchedule(true)}
                >
                  Clear
                </button>
              </div>
              <p className="muted small" style={{ marginBottom: 0 }}>
                Technicians can't take this repair before the scheduled date.
                Clear it to make it available right away.
              </p>
              {schedMsg && (
                <p className="small" style={{ marginBottom: 0 }}>
                  {schedMsg}
                </p>
              )}
            </div>
          )}

          {attempts.length > 0 && (
            <>
              <h4 className="thread-title">Attempt history</h4>
              {attempts.map((a, i) => (
                <div key={a.id} className={`attempt ${a.result}`}>
                  <div className="attempt-top">
                    <strong>
                      Attempt {i + 1} ·{" "}
                      {a.result === "successful" ? "Successful" : "Failed"}
                    </strong>
                    <span className="muted small">
                      {a.takenAt && a.finishedAt
                        ? formatDuration(a.finishedAt - a.takenAt)
                        : ""}
                    </span>
                  </div>
                  <div className="small">
                    Technician: {a.techName}
                    {a.helperName ? ` (helped by ${a.helperName})` : ""}
                  </div>
                  <div className="small muted">
                    Taken: {formatDateTime(a.takenAt)}
                  </div>
                  <div className="small muted">
                    Finished: {formatDateTime(a.finishedAt)}
                  </div>
                  {formatMaterials(a.materials) && (
                    <div className="small">
                      Materials: {formatMaterials(a.materials)}
                    </div>
                  )}
                </div>
              ))}
            </>
          )}

          <h4 className="thread-title">Discussion</h4>

          {comments.length === 0 && (
            <p className="muted small">
              No comments yet. Start the conversation below.
            </p>
          )}

          {comments.map((c) => {
            const mine = c.authorId === profile.id;
            const myReaction = c.reactions?.[profile.id];
            const counts = {};
            Object.values(c.reactions || {}).forEach((t) => {
              counts[t] = (counts[t] || 0) + 1;
            });
            const orig = c.replyTo
              ? comments.find((x) => x.id === c.replyTo.id)
              : null;

            return (
              <div
                key={c.id}
                id={`c-${c.id}`}
                className={`bubble-row ${mine ? "mine" : ""}`}
              >
                <div className="bubble-meta">
                  {mine ? "You" : c.authorName} · {c.authorRole} ·{" "}
                  {formatDateTime(c.createdAt)}
                </div>

                {c.unsent ? (
                  <div className="bubble unsent">
                    <Ghost size={15} /> This message was unsent
                  </div>
                ) : (
                  <div
                    className="msg-line"
                    onTouchStart={swipeStart}
                    onTouchMove={(e) => swipeMove(e, mine)}
                    onTouchEnd={(e) => swipeEnd(e, c)}
                    onTouchCancel={(e) => swipeEnd(e, null)}
                  >
                    <div className="bubble">
                      {c.replyTo && (
                        <button
                          type="button"
                          className="quote"
                          onClick={() => jumpTo(c.replyTo.id)}
                        >
                          <strong>{c.replyTo.authorName}</strong>
                          <span>
                            {orig?.unsent
                              ? "This message was unsent"
                              : c.replyTo.text ||
                                (c.replyTo.hasImage ? "📷 Photo" : "")}
                          </span>
                        </button>
                      )}
                      {c.text && <div>{c.text}</div>}
                      {c.image && (
                        <img
                          className="bubble-img"
                          src={c.image}
                          alt="Attachment"
                          onClick={() => setViewer(c.image)}
                        />
                      )}
                    </div>

                    <div className="msg-actions">
                      <button
                        type="button"
                        className="msg-act"
                        title="React"
                        onClick={(e) => openPicker(e, c)}
                      >
                        <Smile size={16} />
                      </button>
                      <button
                        type="button"
                        className="msg-act"
                        title="Reply"
                        onClick={() => startReply(c)}
                      >
                        <Reply size={16} />
                      </button>
                      {mine && (
                        <button
                          type="button"
                          className="msg-act"
                          title="Unsend"
                          onClick={() => unsend(c)}
                        >
                          <Undo2 size={16} />
                        </button>
                      )}
                    </div>
                  </div>
                )}

                {!c.unsent && REACTIONS.some((r) => counts[r.key]) && (
                  <div className="reacts">
                    {REACTIONS.filter((r) => counts[r.key]).map((r) => (
                      <button
                        key={r.key}
                        type="button"
                        title="See who reacted"
                        className={`react-chip ${myReaction === r.key ? "on" : ""}`}
                        onClick={() => setReactView(c.id)}
                      >
                        {r.emoji}
                        <span>{counts[r.key]}</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
            );
          })}
          <div ref={endRef} />
        </div>

        {replyingTo && (
          <div className="reply-bar">
            <div className="reply-bar-text">
              <strong>
                Replying to{" "}
                {replyingTo.authorId === profile.id
                  ? "yourself"
                  : replyingTo.authorName}
              </strong>
              <span>
                {replyingTo.text || (replyingTo.image ? "📷 Photo" : "")}
              </span>
            </div>
            <button
              type="button"
              className="icon-btn dark"
              onClick={() => setReplyingTo(null)}
              aria-label="Cancel reply"
            >
              <X size={18} />
            </button>
          </div>
        )}

        {(image || imgError) && (
          <div className="chat-preview">
            {image && (
              <div className="chat-preview-item">
                <img
                  src={image}
                  alt="To send"
                  onClick={() => setViewer(image)}
                />
                <button
                  type="button"
                  className="chat-preview-x"
                  onClick={() => setImage(null)}
                  aria-label="Remove image"
                >
                  <X size={14} />
                </button>
              </div>
            )}
            {imgError && (
              <span className="small" style={{ color: "var(--red-text)" }}>
                {imgError}
              </span>
            )}
          </div>
        )}

        <form className="chat-input" onSubmit={send}>
          <input
            ref={fileRef}
            type="file"
            accept="image/*"
            hidden
            onChange={pickImage}
          />
          <button
            type="button"
            className="btn btn-icon attach-btn"
            title="Attach image"
            onClick={() => fileRef.current?.click()}
          >
            <ImagePlus size={18} />
          </button>
          <input
            ref={inputRef}
            placeholder={replyingTo ? "Write a reply…" : "Write a comment…"}
            value={text}
            onChange={(e) => setText(e.target.value)}
            maxLength={1000}
          />
          <button
            className="btn btn-primary btn-icon"
            disabled={(!text.trim() && !image) || sending}
          >
            <Send size={16} />
          </button>
        </form>
        {picker && (
          <>
            <div className="picker-shield" onClick={() => setPicker(null)} />
            <div
              className="react-picker"
              style={{ top: picker.top, left: picker.left }}
            >
              {REACTIONS.map((r) => {
                const target = comments.find((x) => x.id === picker.id);
                return (
                  <button
                    key={r.key}
                    type="button"
                    title={r.label}
                    className={`react-opt ${target?.reactions?.[profile.id] === r.key ? "on" : ""}`}
                    onClick={() => target && react(target, r.key)}
                  >
                    {r.emoji}
                  </button>
                );
              })}
            </div>
          </>
        )}

        {viewList.length > 0 && (
          <>
            <div
              className="react-sheet-shield"
              onClick={() => setReactView(null)}
            />
            <div className="react-sheet">
              <div className="react-sheet-head">
                <strong>Reactions</strong>
                <button
                  type="button"
                  className="icon-btn dark"
                  onClick={() => setReactView(null)}
                  aria-label="Close"
                >
                  <X size={18} />
                </button>
              </div>
              {viewList.map((p) => (
                <button
                  key={p.uid}
                  type="button"
                  className="react-person"
                  disabled={!p.me}
                  onClick={() => {
                    if (!p.me) return;
                    react(viewed, p.type); // same type again = removes my reaction
                    if (viewList.length <= 1) setReactView(null);
                  }}
                >
                  <span className="avatar-sm">{p.name[0]?.toUpperCase()}</span>
                  <span className="react-person-info">
                    <strong>{p.name}</strong>
                    {p.me && <span className="small muted">Tap to remove</span>}
                  </span>
                  <span className="react-person-emoji">{p.emoji}</span>
                </button>
              ))}
            </div>
          </>
        )}
      </aside>
      {viewer && <ImageLightbox src={viewer} onClose={() => setViewer(null)} />}
    </div>
  );
}

function Row({ k, v }) {
  return (
    <div className="detail-row">
      <span className="k">{k}</span>
      <span>{v || "—"}</span>
    </div>
  );
}
