import { useEffect } from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";

export default function ImageLightbox({ src, onClose }) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  // React events bubble through the React tree even from a portal,
  // so every click here must be stopped before it reaches the chat drawer.
  function close(e) {
    e.stopPropagation();
    onClose();
  }

  return createPortal(
    <div className="lightbox" onClick={close}>
      <button type="button" className="lightbox-close" onClick={close} aria-label="Close image">
        <X size={24} />
      </button>
      <img src={src} alt="Attachment" onClick={(e) => e.stopPropagation()} />
    </div>,
    document.body
  );
}