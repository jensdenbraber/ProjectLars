---
status: accepted
---

# The Dashboard builds its own components, styled with CSS Modules, on no component library

The Dashboard's "IJsbeer" look is bespoke throughout: soft cards with Warning rings, a segmented control whose Pending option shows moving stripes, tanks drawn as tanks, a rail on the Panel and a tab bar on Phones, rounded banners, and a "Verloop" chart with gaps, bands and on/off strips. We build all of it as our own React components on semantic HTML. Each component has its own CSS Module, and one set of design tokens lives in CSS custom properties, with light and dark swapped by `data-theme`. The chart and the icons are our own SVG. There is no component library, headless library, chart library or icon package.

Today's Dashboard uses MUI, so a reader may expect the redesign to keep it. We don't, because a library supplies the easy parts and gets in the way of the rest. Nearly every MUI component would need overriding to look like IJsbeer, and MUI's Emotion styles are computed at runtime on the Pi 4. Headless libraries (Base UI, React Aria, Radix) are best at popovers, comboboxes and focus traps, and none of those appear in the decided screens. The prototypes already build every piece in plain HTML, CSS and SVG, so the components start as a port of them.

## Considered options

- **MUI, as today**, themed to IJsbeer.
- **A headless library with our own styling**: Base UI, React Aria or Radix.
- **Tailwind CSS or vanilla-extract** instead of CSS Modules: one more build plugin and dialect, and the state looks would still end up as custom CSS.
- **A chart library** (Recharts, uPlot) and **an icon package** (lucide-react).

## Consequences

- When a screen needs a widget that native HTML handles badly (a popover picker in Settings, say), add React Aria or Base UI for that one widget rather than a full library.
- Accessibility is ours to keep: semantic elements and roles, which the component tests query by.
- Moving to a library later means restyling every component.

Decided in [UI approach: component library or own components](https://github.com/jensdenbraber/ProjectLars/issues/87).
