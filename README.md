# OrderApp — a beginner's guide to the codebase

A UIKit + storyboard restaurant ordering app. It fetches a menu from a local
server, lets you add items to an order, and submits that order.

This document explains every class, button, and connection, and lists the known
gaps. It assumes you know basic Swift syntax but not UIKit.

---

## 1. What the app does

```
Menu tab                          My Order tab
   │                                   │
Categories list                   Order list
   │  (tap a category)                 │  (Submit button)
Menu items list                        └──> POST /order ──> "ready in N minutes"
   │  (tap an item)
Item detail  ──(Add to Order)──> shared order
```

The server is expected at `http://localhost:8080` with three endpoints:

| Method | Path | Returns |
|---|---|---|
| GET | `/categories` | `{"categories": ["appetizers", …]}` |
| GET | `/menu?category=salads` | `{"items": [ … ]}` |
| POST | `/order` | `{"preparation_time": 50}` |

Images are served at `/images/<id>.png`.

---

## 2. Startup

**`AppDelegate`** — the first object created at launch. Handles process-level
events. Uncustomized, which is normal on modern iOS.

**`SceneDelegate`** — manages one window ("scene"). On iPhone there is exactly
one. It contains one deliberate customization:

```swift
tabBarController.viewControllers?.forEach { _ = $0.view }
```

UIKit is **lazy**: a screen's `viewDidLoad` doesn't run until its view is
needed. Touching `.view` forces it. We need that because
`OrderTableViewController.viewDidLoad` is where the order screen subscribes to
order changes — without this, the tab badge wouldn't appear until the user first
opened that tab.

**`Main.storyboard`** — a visual document describing the screens and the
transitions between them. At launch iOS builds its `initialViewController`, the
tab bar controller.

---

## 3. Navigation containers (no code written for these)

**`UITabBarController`** — the bottom bar. Root of everything. Its two children
are attached by `relationship="viewControllers"` segues, meaning *permanent
containment*, not navigation: both tabs exist from launch, so switching tabs
never rebuilds them and the order survives.

**`UINavigationController`** (one per tab) — the top bar, managing a *stack* of
screens. Push slides in from the right; the back button pops. The Menu tab's
stack is `Categories → Menu Items → Item Detail`. The back button and titles are
automatic.

---

## 4. The screens

### `CategoryTableViewController`

Lists category names. A `UITableViewController` — a screen that *is* a list.

`viewDidLoad` starts a `Task { }` and calls
`try await menuController.fetchCategories()`. `async`/`await` suspends that
block until the server replies **without freezing the UI**.

**The table view data source pattern** — all four lists in this app use it. The
table doesn't hold your data; it interrogates you for it:

| Method | The table asks | Answer here |
|---|---|---|
| `numberOfSections(in:)` | how many groups? | `1` |
| `numberOfRowsInSection:` | how many rows? | `categories.count` |
| `cellForRowAt:` | give me row N's cell | a configured cell |

`dequeueReusableCell(withIdentifier:)` **recycles** cells — 500 rows use about
12 cell objects. The identifier must exactly match the storyboard prototype or
the app crashes.

`updateUI(with:)` stores data *then* calls `tableView.reloadData()`, which makes
the table re-ask every question. Order matters.

`displayError` guards on `viewIfLoaded?.window != nil` — "am I on screen?" You
cannot present an alert from an off-screen screen.

### `MenuTableViewController`

Items in one category. `var category: String` is set from outside, by the
previous screen, before this screen appears.

```swift
required init?(coder: NSCoder) { super.init(coder: coder) }
```

`init?(coder:)` is **the initializer the storyboard uses**. This is where the
original crash lived: it was `fatalError(...)`, so every category tap killed the
app. See §6.

Its `configure` loads a thumbnail asynchronously, with a critical guard:

```swift
guard let currentIndexPath = tableView.indexPath(for: cell),
      currentIndexPath == indexPath else { return }
```

Because cells are recycled, a slow download could otherwise paint row 0's photo
into a cell now showing row 14 — the classic "wrong images while scrolling" bug.

### `MenuItemDetailViewController`

The only non-list screen, so its contents are laid out with Auto Layout (§8).

```swift
@IBOutlet weak var nameLabel: UILabel!
```

- `@IBOutlet` — Interface Builder may connect to this.
- `weak` — the view hierarchy owns the label, not this screen. Avoids a cycle.
- `!` — nil until the storyboard wires it, then always set. **An outlet that
  isn't connected in the storyboard crashes the instant you touch it.**

`var menuItem: MenuItem?` is optional because the storyboard builds the screen
empty and the previous screen fills it in a moment later.

### `OrderTableViewController`

The basket. It holds **no array of its own** — it reads
`MenuController.shared.order` directly, so it can never disagree with what was
added.

Editing: `canEditRowAt → true` enables swipe-to-delete, and
`commit editingStyle:` removes from the **model only**:

```swift
MenuController.shared.order.remove(at: indexPath.row)
```

It never touches the table. The removal fires a notification that reloads the
table and updates the badge — one code path for every kind of change.

`updateBadge()` targets `navigationController?.tabBarItem`, not `tabBarItem`,
because the tab bar's children are the *navigation controllers*. Setting your
own would silently do nothing.

---

## 5. Every button

| Button | Where it's defined | Mechanism |
|---|---|---|
| Add to Order | storyboard | `@IBAction`, `touchUpInside` |
| Submit | code | `UIBarButtonItem` target/action |
| Edit | UIKit built-in | `editButtonItem` |
| Back | UIKit automatic | navigation stack |
| Alert buttons | code | `UIAlertAction` |
| Menu / My Order tabs | storyboard | `tabBarItem` + SF Symbols |

**`@IBAction`** is the mirror of `@IBOutlet`: outlet points code→view, action
points view→code. `touchUpInside` means press *and* release inside the button,
so sliding your finger off cancels — that's why iOS buttons feel forgiving.

**Submit** uses **target/action**, the older mechanism `@IBAction` is built on:
"when tapped, send `submitTapped` to `self`." `#selector` names the method for a
runtime lookup, which is why the method needs `@objc`. The button is disabled
while the order is empty, and while a submission is in flight so you can't
double-submit.

**Alert styles** carry meaning to users: `.default` ordinary, `.cancel` always
sorted to the bottom and harmless, `.destructive` red for irreversible actions.
`preferredStyle: .alert` is a centered box; `.actionSheet` slides up for a
choice.

On iPad an action sheet is a popover and **must** be anchored or iOS crashes:

```swift
alert.popoverPresentationController?.barButtonItem = submitButton
```

---

## 6. How screens connect: segues

A **segue** is a storyboard-defined transition. Both of ours are `kind="show"`
(push) and attached to a **prototype cell**, meaning "any row tap runs this."
No tap-handling code needed.

Passing data is the part you write. When a segue fires, UIKit calls:

```swift
override func prepare(for segue: UIStoryboardSegue, sender: Any?)
```

```swift
guard let dest = segue.destination as? MenuTableViewController else { return }
guard let cell = sender as? UITableViewCell,
      let indexPath = tableView.indexPath(for: cell),
      indexPath.row < categories.count else { return }
dest.category = categories[indexPath.row]
```

- `segue.destination` is the incoming screen, typed generically; `as?` checks it
  safely.
- `sender` is whatever triggered the segue — for a cell segue, the tapped cell.
  Converting it back to an index path tells you which row was tapped.

### Why not `@IBSegueAction`?

`@IBSegueAction` is a newer approach that passes data through a custom
initializer, letting the property be `let`. It's arguably nicer — but it only
works if the segue is **explicitly connected to that method in Interface
Builder**. In this project it never was, which is exactly why the app crashed:
the storyboard fell back to `init?(coder:)`, which was a `fatalError`.
`prepare(for:sender:)` needs no such connection — UIKit always calls it.

---

## 7. `MenuController` — the data layer

```swift
static let shared = MenuController()
```

One instance, app-wide, reachable as `MenuController.shared`. Correct for the
order: every screen must see the *same* basket. (Singletons are convenient but
easy to overuse — global mutable state makes testing harder. For a basket in an
app this size, it's the standard pragmatic choice.)

### Networking

Every request follows one shape:

1. Build the URL. `URLComponents` handles `?category=salads` **and its
   escaping** — never concatenate query strings by hand.
2. `let (data, response) = try await URLSession.shared.data(from: url)`.
3. **Check for HTTP 200.** A 404 still "succeeds" as a network call; without
   this check you'd parse an error page as menu data.
4. Decode with `JSONDecoder`.

`submitOrder` differs by being a POST: `httpMethod`, a
`Content-Type: application/json` header, and an encoded `httpBody`.

`async throws` promises "this takes time and may fail," forcing callers to write
`try await` and to handle failure — a compile-time nudge to think about errors.

### The order and its notification

```swift
var order: [MenuItem] = [] {
    didSet { NotificationCenter.default.post(name: Self.orderUpdatedNotification, object: nil) }
}
```

`didSet` is a **property observer**, so *every* mutation announces itself — you
cannot forget to notify. `NotificationCenter` is broadcast messaging: the poster
doesn't know who listens. That decoupling means `MenuController` knows nothing
about screens or badges, and the detail screen never talks to the order screen.

### Image cache

`NSCache<NSURL, UIImage>` is a dictionary iOS may empty under memory pressure —
right for images, which are large and re-downloadable. `fetchImage` checks the
cache before hitting the network.

---

## 8. Models

```swift
struct MenuItem: Codable {
    var id: Int
    var detailText: String   // "description" in JSON
    var imageURL: URL        // "image_url" in JSON
    …
}
```

**`struct` vs `class`:** structs are *value types* — assignment copies, so a
copy can't be mutated behind your back. Models are conventionally structs; view
controllers are classes because UIKit requires it and screens have identity.

**`Codable`** makes the compiler write your JSON parsing from property names.

**`CodingKeys`** is the translation table for names that differ — JSON's
`description` collides with an existing Swift property, and `image_url` isn't
camelCase. Once you write this enum, **every** property must be listed.

**Response wrappers** mirror the JSON shape exactly, because the server returns
`{"categories": [...]}`, not a bare array. Your Swift structure must match the
JSON structure or decoding throws. This is what caused a real bug:
`OrderResponse` decoded `prep_time` while the server sends `preparation_time`,
so every submit failed at the last step.

### Dead files

- **`Categories.swift`** — duplicate of `CategoriesResponse`, unreferenced. Its
  `CodingKeys` is a no-op (maps a name to itself).
- **`Order.swift`** — unused, and has a typo: `menultems` (lowercase L).
- **`PrepTime.swift`** — entirely commented out. Ironically it had the correct
  `preparation_time` key all along.

Deleting the first two would leave the app identical.

---

## 9. Auto Layout (the detail screen)

Instead of fixed coordinates, you declare **relationships** and iOS solves them
for the actual screen size:

- image top = safe area top + 8, leading/trailing = ±20, height 220
- name top = image bottom + 16
- price top = name bottom + 8, description top = price bottom + 16
- button bottom = safe area bottom − 20, height 50

**Safe area** excludes the notch/Dynamic Island, home indicator, and bars — pin
to it and content never hides behind hardware.

**`translatesAutoresizingMaskIntoConstraints = false`** on every constrained
view means "ignore my drawn frame, use my constraints." Without it the two
layout systems fight and you get conflict warnings.

`numberOfLines = 0` on the description means *unlimited*, wrapping as needed.

---

## 10. Reading the storyboard XML

- **`id="Yq3-1n-Rc8"`** — every object has a unique ID; segues, outlets, and
  constraints refer to them. This is why storyboards merge badly in git.
- **`customClass` + `customModule`** — the bridge to your Swift class. Misspell
  it and you silently get a plain `UIViewController` with no outlets connected.
- **`<rect key="frame">`** — design-time canvas hints only. With Auto Layout on,
  constraints win. Don't hand-fix these.
- **`<placeholder placeholderIdentifier="IBFirstResponder">`** — a stand-in for
  "whatever has keyboard focus." Xcode adds one to every scene; unused here.
- **`<resources>`** — manifest of SF Symbols and system colors used in the file.
- **`appearance="light"`** on `<device>` — canvas preview only, not a dark-mode
  setting.

**Every table view has two outlets:**

- **dataSource** — "what should I display?" (row counts, cells)
- **delegate** — "what should I do when something happens?" (selection, swipes)

`UITableViewController` connects these for you. In a plain `UIViewController`,
forgetting them gives an empty list with no error — a top-five beginner mystery.

---

## 11. Project structure

- **`project.pbxproj`** — the project database (files per target, build
  settings). Xcode groups and disk folders are tracked *separately*, which is
  how a reorganization can leave phantom paths behind.
- **`xcuserdata/`** — personal window layout and breakpoints. Never commit;
  covered by `.gitignore`.
- **Three targets:** `OrderApp`, `OrderAppTests`, `OrderAppUITests`. The two test
  targets contain only Xcode's templates, so **there is no real test coverage**.
  `MenuController`'s decoding is the best place to start — the
  `prep_time`/`preparation_time` bug is exactly what a three-line test catches.
- **`Info.plist`** — app settings read before your code runs. Note
  `NSAppTransportSecurity → NSAllowsLocalNetworking = false`. **App Transport
  Security** requires HTTPS; plain `http://` is normally blocked. It works today
  only because `localhost` is treated specially. Testing against your Mac's real
  IP from a physical device *will* be blocked until this is `true`.
- **`Info 2.plist`** — a dead duplicate from the file reorg. Build settings point
  at `OrderApp/Info.plist`; nothing reads this one. Safe to delete.

---

## 12. End-to-end trace

Tapping "Ham and mushroom ravioli":

1. The cell's segue fires; UIKit builds `MenuItemDetailViewController` via
   `init?(coder:)` and connects its five outlets.
2. UIKit calls `prepare(for:sender:)` on `MenuTableViewController`, which
   converts the tapped cell to a row, grabs the `MenuItem`, and assigns it.
3. The nav controller pushes the screen, with an automatic back button.
4. `viewDidLoad` → `updateUI()` → labels filled, `Task` fetches the photo.
5. The photo arrives (or comes from cache) and appears.
6. Tapping **Add to Order** → `touchUpInside` → `addToOrderButtonTapped(_:)` →
   `MenuController.shared.addToOrder(item)`.
7. `append` triggers `didSet`, which posts `orderUpdatedNotification`.
8. `OrderTableViewController` — alive since launch — reloads, sets the badge to
   "1", enables **Submit**.
9. **Submit** → total in an action sheet → confirm → POST → "ready in 50
   minutes" → OK clears the order → badge disappears.

---

## 13. Known bugs and gaps

### Bugs

1. **The Add to Order animation does nothing visible.** An animation block is
   not a sequence of steps — UIKit runs the closure once and animates to the
   *final* value. The code sets `scale 2.0` then `.identity` in the same block,
   so it animates from identity to identity. Needs a two-phase animation
   (grow, then spring back in a completion).
2. **`MenuController` has a latent data race.** It's a class with mutable state
   (`order`, `imageCache`) touched from several `Task` blocks. It compiles only
   because the project is on `SWIFT_VERSION = 5.0`; under Swift 6 it's an error.
   Fix is one line: mark the class `@MainActor`.
3. **`Info 2.plist` is dead** and should be deleted.

### Gaps

1. **No loading feedback** — a blank screen between tap and rows appearing reads
   as broken.
2. **No empty state** — an empty order shows a blank list.
3. **The order doesn't survive relaunch** — it's an in-memory array. Persisting
   is what the unused `Order: Codable` struct was presumably for.
4. **`baseURL` is hardcoded and force-unwrapped.**
5. **Rows stay highlighted** after returning from the detail screen — nothing
   calls `deselectRow`.
6. **No accessibility pass** — the image view has no accessibility label.
7. **`NSCache` has no `countLimit`.**
8. **No pull-to-refresh** — a server-side menu change needs an app restart.

---

## 14. Running it

The app needs the menu server on port 8080. Verify with:

```bash
curl -s http://localhost:8080/categories
```

Then build and run from Xcode against any iOS simulator.
