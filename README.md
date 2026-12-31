# gravity — 2D Truss & Frame Analysis for iOS

An iOS-first Flutter app for interactive **2D Truss and Rigid Frame structural analysis** powered by the **Direct Stiffness Method (DSM)**, featuring live SI/US unit conversion, internal force diagrams (`N`, `V`, `M`, deformed shape), and a **step-by-step mathematical explanation with full copyable text solutions**.

## Key Features

- **2D Truss & Rigid Frame Analysis (DSM)**
  - Supports pinned, horizontal roller, vertical roller, and fixed supports.
  - Handles nodal forces (`Fx`, `Fy`), nodal moments (`Mz`), uniform distributed loads (`wy`), and member point loads (`Py` at any ratio `a/L`).
  - Exact Hermite cubic + clamped particular deflection curves and cut-section `N(x)`, `V(x)`, `M(x)` diagrams with sharp point-load discontinuities.
  - Automatic static indeterminacy calculation (`Ds`) and unstable mechanism detection.
- **Step-by-Step Explanation & Full Text Solution**
  - Open **Solution** from the top bar or **Results → View Full Step-by-Step Solution**.
  - View collapsible textbook steps covering:
    1. Problem Setup & Static Determinacy
    2. Coordinate System & DOF Numbering
    3. Member Properties, Transformation `[T]`, Local `[k']` & Global `[k]` Stiffness Matrices
    4. Fixed-End Forces `{q_f}` & `{Q_f}` (for frame member loads)
    5. Global Assembly `[K_ff] {d_f} = {F_f}`
    6. Nodal Displacements `{d}`
    7. Support Reactions `{R}`
    8. Member End Forces & Internal Actions
    9. Global Static Equilibrium Verification (`ΣFx`, `ΣFy`, `ΣMo`)
  - Switch between **Step-by-Step Guide** and **Full Text Solution** with one-tap **Copy** and a **Matrices ON/OFF** toggle.
- **Live SI Metric & US Customary Units**
  - Internally stored in canonical SI base units (`N`, `m`, `Pa`, `m²`, `m⁴`) with zero rounding drift when toggling between **SI** (`kN, m, GPa, cm², cm⁴, mm`) and **US** (`kip, ft, ksi, in², in⁴, in`).
- **Interactive iOS Drafting Canvas**
  - Pan, pinch/scroll zoom, drag nodes with grid snapping, add/connect/delete nodes & members, and undo/redo.
  - Tap any member for zoomed `N(x)`, `V(x)`, `M(x)`, `δ(x)` diagrams with a station scrubber slider.
- **Built-in Textbook Presets**
  - Portal Frame, Pratt Truss, 2-Story RC Moment Frame, Warren Truss, Propped Cantilever Beam, and 2-Span Continuous Beam.

## Running Tests & Web Preview

```bash
cd structlab
flutter analyze
flutter test
flutter run -d chrome
```

## Building & Archiving for iOS (macOS / Xcode or CI)

This repository includes the full `ios/` Xcode runner project configured with display name `gravity` and bundle ID `com.structlab.app`.

On a Mac with Xcode installed:

```bash
cd structlab
flutter pub get
cd ios && pod install && cd ..
flutter run -d ios
# Or create an App Store / TestFlight archive:
flutter build ipa --release
```

Alternatively, open `ios/Runner.xcworkspace` in Xcode, set your Apple Developer Team under **Signing & Capabilities**, and build/archive directly to an iPhone, iPad, or TestFlight.
