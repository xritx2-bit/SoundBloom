"""Generate SoundBloom's original Technical SVG icon set (24x24, 1.5px stroke)."""

from pathlib import Path

OUT_DIR = Path(__file__).resolve().parents[1] / "assets" / "icons"

ICONS: dict[str, str] = {
    "home": '<path d="M3 10.5L12 3l9 7.5"/><path d="M5.5 9.5V20a1 1 0 0 0 1 1h4v-5.5a1.5 1.5 0 0 1 3 0V21h4a1 1 0 0 0 1-1V9.5"/>',
    "discover": '<circle cx="12" cy="12" r="9"/><polygon points="15.5 8.5 13.8 13.8 8.5 15.5 10.2 10.2 15.5 8.5"/>',
    "search": '<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>',
    "library": '<path d="M4 5v14"/><path d="M8.5 5v14"/><path d="M13 5l6 1.5V19l-6-1.5V5z"/>',
    "heart": '<path d="M12 20.5s-7.5-4.7-7.5-10A4.3 4.3 0 0 1 8.8 6.2c1.4 0 2.5.7 3.2 1.8.7-1.1 1.8-1.8 3.2-1.8a4.3 4.3 0 0 1 4.3 4.3c0 5.3-7.5 10-7.5 10z"/>',
    "playlist": '<path d="M4 7h11"/><path d="M4 12h11"/><path d="M4 17h7"/><path d="M16 17.5a2 2 0 1 0 4 0 2 2 0 1 0-4 0"/><path d="M20 17.5V9l-4 1"/>',
    "download": '<path d="M12 4v11"/><path d="M7.5 11.5L12 16l4.5-4.5"/><path d="M5 20h14"/>',
    "history": '<path d="M4 12a8 8 0 1 0 2.3-5.6L4 8.7"/><path d="M4 4.5v4.2h4.2"/><path d="M12 7.5V12l3 2"/>',
    "settings": '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06A1.65 1.65 0 0 0 9 4.6a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.77 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>',
    "play": '<polygon points="7 5 19 12 7 19 7 5"/>',
    "pause": '<rect x="6.5" y="5" width="3.5" height="14" rx="1"/><rect x="14" y="5" width="3.5" height="14" rx="1"/>',
    "prev": '<polygon points="18 5 9 12 18 19 18 5"/><line x1="6" y1="5" x2="6" y2="19"/>',
    "next": '<polygon points="6 5 15 12 6 19 6 5"/><line x1="18" y1="5" x2="18" y2="19"/>',
    "shuffle": '<path d="M16 4h4v4"/><path d="M4 19L20 4"/><path d="M20 16v4h-4"/><path d="M15 15l5 5"/><path d="M4 5l5 5"/>',
    "repeat": '<path d="M17 3l4 4-4 4"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><path d="M7 21l-4-4 4-4"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/>',
    "repeat_one": '<path d="M17 3l4 4-4 4"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><path d="M7 21l-4-4 4-4"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/><path d="M11 10l1.5-1.5V15"/>',
    "queue": '<path d="M4 6h16"/><path d="M4 12h10"/><path d="M4 18h10"/><polygon points="17 12 21 15 17 18 17 12"/>',
    "lyrics": '<path d="M5 6h14"/><path d="M5 11h10"/><path d="M5 16h7"/><circle cx="17.5" cy="16.5" r="2.5"/><path d="M20 16.5V10"/>',
    "fullscreen": '<path d="M8 3H4a1 1 0 0 0-1 1v4"/><path d="M16 3h4a1 1 0 0 1 1 1v4"/><path d="M8 21H4a1 1 0 0 1-1-1v-4"/><path d="M16 21h4a1 1 0 0 0 1-1v-4"/>',
    "fullscreen_exit": '<path d="M3 8h4a1 1 0 0 0 1-1V3"/><path d="M21 8h-4a1 1 0 0 1-1-1V3"/><path d="M3 16h4a1 1 0 0 1 1 1v4"/><path d="M21 16h-4a1 1 0 0 0-1 1v4"/>',
    "volume_high": '<polygon points="11 5 6 9 2.5 9 2.5 15 6 15 11 19 11 5"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M18.5 6a8.5 8.5 0 0 1 0 12"/>',
    "volume_mute": '<polygon points="11 5 6 9 2.5 9 2.5 15 6 15 11 19 11 5"/><path d="M16 9l5 6"/><path d="M21 9l-5 6"/>',
    "dac": '<rect x="3" y="7" width="18" height="10" rx="2"/><circle cx="8" cy="12" r="1.5"/><path d="M13 10.5h4"/><path d="M13 13.5h2.5"/>',
    "bit_perfect": '<path d="M12 3l7 3v5c0 4.8-3 8.8-7 10-4-1.2-7-5.2-7-10V6l7-3z"/><path d="M9 12l2 2 4-4"/>',
    "eq": '<line x1="6" y1="4" x2="6" y2="20"/><line x1="12" y1="4" x2="12" y2="20"/><line x1="18" y1="4" x2="18" y2="20"/><circle cx="6" cy="9" r="2"/><circle cx="12" cy="15" r="2"/><circle cx="18" cy="10" r="2"/>',
    "headphones": '<path d="M3 14v-2a9 9 0 0 1 18 0v2"/><rect x="3" y="13" width="4" height="7" rx="2"/><rect x="17" y="13" width="4" height="7" rx="2"/>',
    "iem": '<path d="M6 12a4 4 0 1 1 4 4H8a2 2 0 0 1-2-2v-2z"/><path d="M18 12a4 4 0 1 0-4 4h2a2 2 0 0 0 2-2v-2z"/><path d="M8 16v3a2 2 0 0 0 2 2h4a2 2 0 0 0 2-2v-3"/>',
    "palette": '<circle cx="12" cy="12" r="9"/><circle cx="9" cy="10" r="1"/><circle cx="13" cy="8.5" r="1"/><circle cx="16" cy="11.5" r="1"/><path d="M12 21a2.5 2.5 0 0 1 0-5h1.5a2 2 0 0 0 2-2"/>',
    "effects": '<circle cx="12" cy="12" r="8"/><path d="M5 13c2.5-3 5-3 7.5 0s5 3 7.5 0"/><circle cx="12" cy="12" r="2.5"/>',
    "signal_path": '<circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/><path d="M7 12h3"/><path d="M14 12h3"/>',
    "more": '<circle cx="6" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="18" cy="12" r="1.2"/>',
}


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, body in ICONS.items():
        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
            'viewBox="0 0 24 24" fill="none" stroke="currentColor" '
            'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">\n'
            f"  {body}\n"
            "</svg>\n"
        )
        (OUT_DIR / f"{name}.svg").write_text(svg, encoding="utf-8")
    print(f"Generated {len(ICONS)} technical SVG icons in {OUT_DIR}")


if __name__ == "__main__":
    main()
