// Explorer focus/show/hide notifications do not change the cached desktop image.
public static class DeskPagesSnapshotInvalidation {
 public static bool ChangesImage(uint evt){return evt==0x8000 || evt==0x8001 || evt==0x8004 || evt==0x800b || evt==0x800c || evt==0x8015 || evt==0x8019;}
 // Recreated/reordered icons and layout/name notifications are hints. Verify
 // their membership, file stamp and positions before replacing valid pixels.
 // Content-only notifications have no corresponding layout/key change.
 // 0x8015 is CONTENTSCROLLED, not a content-change event. Its viewport is
 // validated in the scene scope. LIVEREGIONCHANGED is a content hint.
 public static bool RequiresPixelRefresh(uint evt){return evt==0x8019;}
}
