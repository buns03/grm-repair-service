import { useEffect, useRef } from "react";
import {
  collection, collectionGroup, limit, onSnapshot, orderBy, query, Timestamp, where,
} from "firebase/firestore";
import { db } from "../firebase";
import { useAuth } from "../context/AuthContext";
import { playSound, unlockAudio } from "../utils/sounds";

// Plays a sound when someone else chats on a task, or takes a task
export function useNotifications() {
  const { profile } = useAuth();
  const uid = profile?.id;
  const last = useRef({});

  useEffect(() => {
    if (!uid) return;

    const ping = (kind) => {
      const now = Date.now();
      if (now - (last.current[kind] || 0) < 1500) return; // never spam
      last.current[kind] = now;
      playSound(kind);
    };

    const unlock = () => unlockAudio();
    window.addEventListener("pointerdown", unlock, { once: true });
    window.addEventListener("keydown", unlock, { once: true });

    // 1. someone took a repair (same query the Repairs page uses, so no extra reads)
    const takenBy = new Map();
    let first = true;
    const offRepairs = onSnapshot(
      query(collection(db, "repairs"), orderBy("createdAt", "desc"), limit(300)),
      (snap) => {
        snap.docChanges().forEach((ch) => {
          const d = ch.doc.data();
          const before = takenBy.get(ch.doc.id);
          takenBy.set(ch.doc.id, d.takenBy || null);
          if (first || ch.type !== "modified" || ch.doc.metadata.hasPendingWrites) return;
          if (!before && d.takenBy && d.takenBy !== uid) ping("taken");
        });
        first = false;
      },
      () => {}
    );

    // 2. someone chatted on any repair (only messages sent from now on)
    const since = Timestamp.fromMillis(Date.now() - 2000);
    const offComments = onSnapshot(
      query(collectionGroup(db, "comments"), where("createdAt", ">", since)),
      (snap) => {
        snap.docChanges().forEach((ch) => {
          if (ch.type !== "added" || ch.doc.metadata.hasPendingWrites) return;
          const d = ch.doc.data();
          if (d.authorId && d.authorId !== uid) ping("chat");
        });
      },
      (err) => console.error("Chat sound needs its index (see the link in this error):", err)
    );

    return () => {
      offRepairs();
      offComments();
      window.removeEventListener("pointerdown", unlock);
      window.removeEventListener("keydown", unlock);
    };
  }, [uid]);
}