# cl-ez-gtk-server

A small Common Lisp toolkit for building GTK4 user interfaces through
[GTK-server](https://github.com/jetmonk/gtk-server-jetmonk), with a CLOS object
model that hides GTK's details.

Status: the seven milestones of the first version are done: the connection
layer, the generated class definitions, the object model, events,
`define-window` with its layout language, the remaining widgets with CSS, and
the canvas. Tested on macOS only so far. See
[DESIGN.md](DESIGN.md) for the whole design.

The manual is in [docs/](docs/src/):

- [Getting started](docs/src/01-getting-started.md)
- [Tutorial: a to-do list](docs/src/02-tutorial.md)
- [Cookbook](docs/src/03-cookbook.md)
- [Troubleshooting](docs/src/04-troubleshooting.md)
- [Widget reference](docs/src/10-widgets.md) and
  [function reference](docs/src/11-functions.md), generated from the toolkit
  by `docs/tools/make-reference.lisp`

`docs/build.sh` builds it as HTML (`docs/html/`) and PDF
(`docs/cl-ez-gtk-server.pdf`) with Pandoc, after running every code block in
it, which also makes its pictures.

## Requirements

- GTK-server with GTK4, in the gtk-server-jetmonk variant (or upstream 2.4.7
  with its patches): `gtk-server-gtk4` on the `PATH`, or set
  `ezgtk:*gtk-server-program*` to its full path. On macOS, use
  gtk-server-jetmonk from October 26, 2026 (commit fc69f25) or later, or
  windows will not follow the system's light or dark appearance (the toolkit
  warns about this).
- A Common Lisp with ASDF; tested with SBCL 2.6 on macOS (Apple Silicon).
- `bordeaux-threads` (for example from Quicklisp). `uiop` comes with ASDF.
- For the canvas only (`cl-ez-gtk-server/canvas`): `cffi` and `cl-cairo2`,
  and the Cairo library where cffi finds it. With MacPorts, add
  `(push "/opt/local/lib/" cffi:*foreign-library-directories*)` to your Lisp's
  init file.

## What works so far

### Widgets as CLOS objects

```lisp
(asdf:load-system "cl-ez-gtk-server")
(use-package :ezgtk)

(start-gtk-server)

(let ((window (make-instance 'window :title "Hello" :default-width 300))
      (box (make-instance 'box :orientation :vertical :spacing 8 :margin-top 12))
      (name (make-instance 'entry :placeholder-text "Your name"))
      (greeting (make-instance 'label :label "Hello!" :halign :start)))
  (add-child window box)
  (add-child box name)
  (add-child box greeting)
  (setf (label greeting) "Hello, world!")
  (setf (visible window) t)
  (text name))                     ; => what was typed into the entry
```

On macOS, the green button of a window zooms it rather than making it full
screen, because GTK cannot take a window out of full screen there;
`(start-gtk-server :full-screen t)` allows it anyway. Large windows on a
display in a scaled resolution ("looks like" a size that is not half the
panel's pixels) come out black and distorted: a GTK bug, which the display's
default resolution avoids.

`start-gtk-server` also starts the event loop, a background thread that runs
GTK's main loop every 10 ms, so windows appear and redraw by themselves and the
REPL stays free. GTK-server stops when Lisp exits (on SBCL, CCL and ECL also
when `stop-gtk-server` was not called), and its temporary files are removed.

- 37 classes: `widget` (abstract), `window`, `box`, `grid`, `label`,
  `button`, `toggle-button`, `check`, `switch`, `entry`, `text-view`,
  `range` (abstract), `scale`, `spin`, `drop-down`, `progress`, `picture`,
  `scrolled`, `frame`, `separator`, `list-base` (abstract), `list-view`,
  `list-box`, `column-view`, `menu-bar`, `menu-button`, `notebook`,
  `paned`, `expander`, `header-bar`, `calendar`, `image`, `spinner`,
  `link-button`, `search-entry`, `password-entry`, `level-bar`.
- Every GTK property is an accessor with `setf`, and an initarg: `(label l)`,
  `(setf (halign l) :center)`. Enums are keywords, flags are lists of
  keywords: `(setf (input-hints e) '(:spellcheck :lowercase))`;
  `(enum-keywords 'align)` lists the choices. Properties are not slots:
  use the accessors, not `slot-value`.
- `(property object "gtk-name")` reads or sets any property by its GTK name.
- `add-child` and `remove-child` for windows, boxes, grids (`:column`,
  `:row`, `:width`, `:height`), scrolled windows, frames, list boxes
  (`:position`), notebooks (`:tab`), paned views (two children), expanders
  and header bars (`:pack`); `children` and `container` give the tree.
  Removed widgets stay usable.
- `destroy` destroys a window or widget and everything in it.
- Objects GTK returns, like `(parent widget)` or `(child window)`, are the
  same Lisp instances; `find-object` wraps handles from raw GTK calls.
- Subclass with a plain `defclass`, adding your own slots.

Some widgets need more than their GTK properties. Each of these is an
accessor with `setf` and an initarg:

| Widget | Accessors |
|---|---|
| `text-view` | `text`: the whole text, any length |
| `drop-down` | `items`: the choices, a list of strings; `selected-text` (`selected` is the index) |
| `list-view` | the same as `drop-down`; `selected` is -1 when nothing is selected |
| `list-box` | `selected` (-1 for none), `selected-child`, `selected-children` |
| `column-view` | `rows`, `row-at`, `cell`, `add-row`, `selected`, `selected-row`, `sort-by` |
| `scale`, `spin` | `value`, `minimum`, `maximum`, `step-size`; the range is 0 to 100 in steps of 1 unless given |
| `picture` | `filename`: the image file it shows |
| `notebook` | `current-child`, `tab-label`; `page` is the index of the tab shown |
| `calendar` | `date`: `(year month day)`, months from 1 |

```lisp
(make-instance 'drop-down :items '("Red" "Green" "Blue") :selected 1)
(make-instance 'scale :minimum 0 :maximum 1 :step-size 0.1 :value 0.5 :draw-value t)
(add-child (make-instance 'scrolled :min-content-height 200)
           (make-instance 'text-view :text "A long text..."))
```

A `list-view` shows a list of strings, scrolling smoothly through thousands
of them; put it in a `scrolled`. `:on-change` reports a new selection,
`:on-activate` a double-click or Enter on a row, with its `:position`.

```lisp
(scrolled :min-content-height 200
  (list-view :name fruit :items '("Apple" "Banana" "Cherry") :on-change 'fruit-chosen))
```

GTK fills the rows itself from a template (`*list-row-template*`), so
scrolling needs no calls to GTK-server; setting 10,000 items takes about
30 ms.

A `list-box` is for rows with more in them. Each child is a row, made of
ordinary widgets with events of their own:

```lisp
(scrolled :min-content-height 200
  (list-box :name tasks :on-activate 'task-chosen
    (row (check :on-toggle 'task-done) "Water the plants")
    (row (check :on-toggle 'task-done) "Write the report")))

(add-child (tasks w) (task-row "Call the bank") :position 0)
```

`children`, positions and event data are about the children you added (GTK
wraps each in a `GtkListBoxRow`, which the toolkit hides). `:on-change`
reports a new selection; `:on-activate` a double-click or Enter, with the
row's `:position` and its widget as `:child`. `:selection-mode` is
`:single` (the default; as in other GTK programs, focusing a row selects
it), `:browse`, `:multiple` or `:none`. Since every row is real widgets, a
list-box suits up to a few hundred rows; build them inside `with-batch`.
For long lists of plain text use `list-view`.
[examples/todo-demo.lisp](examples/todo-demo.lisp) is a to-do list.
[examples/gallery-demo.lisp](examples/gallery-demo.lisp) shows the smaller
widgets: header bar, tabs, paned view, expanders, calendar, search and password
entries, spinner, level bar and link.

A `column-view` is a table: rows of values in columns, which the user sorts
by clicking a column's title. Like a list-view, it makes only the visible
rows, so it handles tens of thousands.

```lisp
(scrolled :min-content-height 300
  (column-view :name files
               :columns '(("Name" :expand t) ("Size" :kind :number) ("Done" :kind :check))
               :rows '(("notes.txt" 1200 t) ("photo.jpg" 340000 nil))
               :on-change 'file-chosen))
```

- A column is a title, or `("Title" :kind kind :expand t :width 80
  :sortable t)`. The kinds: `:text` (the default), `:number` (right
  aligned, sorted numerically), `:check` (shows a check button for a true
  value), `:progress` (a progress bar, 0 to 1) and `:icon` (an icon name,
  like `"folder"`). At most 16 columns.
- A row is a list of values: strings, numbers, `t` and `nil`. A row can
  hold more values than there are columns. The extra values stay in Lisp
  and aren't shown, so a row can carry, say, the pathname it's about.
- `(rows v)` and `(setf (rows v) ...)` get and replace them all.
  `(add-row v row)` appends one and returns its index. `(row-at v i)` gives
  one row, and `(setf (cell v i column) value)` changes one value on screen.
- Rows are always named by their index in `rows`, whatever the sorting on
  screen: `selected` (-1 for none), `selected-row`, and the `:position` of
  `:on-activate`, which also gives the `:row`. `:on-change` reports a newly
  selected row; sorting moves a row but doesn't change it.
- `(sort-by v column :descending)` sorts as a click on the title does;
  `(sort-by v nil)` shows the rows as given.
- Cells are for display: a check cell can't be ticked. For rows you edit
  in place, use a `list-box`.

Setting 10,000 rows of three values takes about 35 ms. The column view needs
gtk-server-jetmonk with "Rows for list models".
[examples/table-demo.lisp](examples/table-demo.lisp) is a file browser.

### Events

```lisp
(let* ((window (make-instance 'window :title "Greeter"))
       (box (make-instance 'box :orientation :vertical :spacing 6))
       (name (make-instance 'entry))
       (greeting (make-instance 'label))
       (button (make-instance 'button :label "Greet"
                              :on-click (lambda (window button &key)
                                          (declare (ignore window button))
                                          (setf (label greeting)
                                                (format nil "Hello, ~a!" (text name)))))))
  (add-child window box)
  (mapc (lambda (w) (add-child box w)) (list name button greeting))
  (setf (visible window) t))
```

- Handlers are given as initargs, or set later with
  `(setf (event-handler widget :on-click) function)`. They are called with the
  window, the widget, and event data as keywords.
- Events: `:on-click` (buttons), `:on-activate` (Enter in an entry or spin
  button), `:on-toggle` (toggle and check buttons, switches), `:on-change`
  (text of an entry, value of a spin button or scale, selection of a
  drop-down), `:on-close` (windows).
- Pointer and keyboard events, on any widget: `:on-press` and `:on-release`
  (with `:x`, `:y`, `:button`, `:modifiers`), `:on-motion` (`:x`, `:y`,
  `:modifiers`), `:on-scroll` (`:direction`: `:up`, `:down`, `:left`,
  `:right`), `:on-key` (`:key`, a character like `#\a` or a keyword like
  `:return` or `:left`; `:keyval`; `:modifiers`, like `(:shift :control)`).
  Coordinates are pixels from the widget's top left corner. Key events go
  to the widget with the keyboard focus.
- Each event is also a generic function: `clicked`, `activated`, `toggled`,
  `changed`, `close-requested`, `pointer-pressed`, `pointer-released`,
  `pointer-moved`, `pointer-scrolled`, `key-pressed`. A subclass can have a method instead of a
  handler: `(defmethod clicked ((b my-button) &key) ...)`.
- `define-handler` writes handler methods for a window class, leaving out
  the arguments a handler does not use:
  `(define-handler greet ((w greeter)) ...)`,
  `(define-handler digit ((w calculator) button) ...)`.
- Handlers run in the event loop thread. An error in a handler is printed and
  the next event is handled (`(setf *handler-errors* :debug)` for the
  debugger instead). Handlers should not block: long work belongs in another
  thread, which can update widgets directly.
- Without the event loop (`(start-gtk-server :event-loop nil)`), call
  `process-events` or `(run)`, which handles events until all windows are
  closed.

Limits of GTK-server, for now:

- Use a gtk-server-jetmonk with its event queue, detailed signals and GTK4
  controller events (its commits "Queue events instead of keeping only the
  last one", "Accept detailed signal names" and "GTK4: pointer and key events
  through event controllers"). With an older GTK-server, several events the
  program causes in one go, such as setting an entry's text twice in one
  handler, may be reported as only the last one, a drop-down's `:on-change`
  ends GTK-server with an error, and pointer events have nonsense
  coordinates.
- A close handler cannot keep the window open.
- Text longer than 1024 characters, read with `text` or `label`, loses its
  last character unless GTK-server has the fix "Return long string results
  whole" (gtk-server-jetmonk).

### Windows and layouts

```lisp
(define-window greeter ()
  ((greetings :initform 0 :accessor greetings))
  (:title "Greeter")
  (:default-size 360 140)
  (:layout
    (column
      (row "Name:" (entry :name name :expand t :on-activate 'greet))
      (button :label "Greet" :on-click 'greet)
      (label :name result))))

(define-handler greet ((w greeter))
  (incf (greetings w))
  (setf (label (result w)) (format nil "Hello, ~a! (#~a)" (text (name w)) (greetings w))))

(open-window 'greeter)
```

- `define-window` defines a window class: the application's slots, a reader
  for each part with a `:name` (`(result w)`), and the window's contents.
  Other options, like `:title`, are default initargs; `make-instance` or
  `open-window` can override them.
- A layout form is `(class initargs... children...)`. `row` and `column` are
  boxes with a spacing of 6; the outermost one gets a margin of 12. A string
  is a label.
- In a `grid`, children take `:column`, `:row`, `:width` and `:height`.
- Every widget also accepts `:name`, `:margin` (all four sides), `:expand`
  (both ways) and `:css-class` (a string or a list).
- Each window has its own parts and state; a subclass inherits the layout.
- `(:header-bar (header-bar ...))` puts a header bar in the window's title
  bar, with its children at the `:pack :start` (the default) or `:end`, or
  in place of the title with `:pack :title`.

```lisp
(define-window viewer ()
  ()
  (:header-bar
    (header-bar (button :label "Open" :on-click 'open-file)
                (menu-button :icon-name "open-menu-symbolic" :pack :end :menu '(("About" about)))))
  (:layout
    (notebook
      (paned :tab "Files" (list-view :name files) (picture :name preview))
      (column :tab "Settings" (expander :label "Advanced" (check :label "Fast mode"))))))
```

- In a `notebook`, each child is a page, with its tab text as `:tab`. A
  `paned` view takes two children, which the user can resize by dragging
  the handle between them; `:paned-position` places it. An `expander` shows
  or hides its one child; `:on-toggle` reports it.
- Events: `:on-change` for a notebook's tab, a calendar's day, and a
  search entry's text (a moment after the last key); `:on-activate` for
  Enter in a search or password entry.

### Menus and keyboard shortcuts

```lisp
(define-window editor ()
  ()
  (:shortcuts '(("F5" reload)))
  (:layout
    (column :margin 0 :spacing 0
      (menu-bar :menu '(("File" ("Open…" open-file :shortcut "<Primary>o")
                                ("Save" save-file :shortcut "<Primary>s")
                                :separator
                                ("Recent" ("notes.txt" open-recent) ("todo.txt" open-recent)))
                        ("View" ("Word wrap" toggle-wrap :toggle t :checked t)
                                ("Small" set-size :radio :small)
                                ("Large" set-size :radio :large :checked t))))
      (text-view :name text :expand t))))

(define-handler toggle-wrap ((w editor) menu &key state) ...)   ; STATE is T or NIL
(define-handler set-size ((w editor) menu &key state) ...)      ; :SMALL or :LARGE
```

- A menu item is `("Label" handler)`, with options `:shortcut`, `:toggle t`
  (a check item), `:radio value` (one choice of several, all with the same
  handler), `:checked t`, and `:enabled nil`. `("Label" item ...)` is a
  submenu, and `:separator` draws a line. A `menu-bar`'s items are its
  menus.
- A `menu-button` (with `:icon-name` or `:label`) pops up a `:menu` of the
  same form, such as `"open-menu-symbolic"` for the usual three-line icon.
- Handlers get the window, the menu bar or button, and `:state` for toggle
  and radio items. `(setf (menu bar) ...)` replaces a menu.
- Shortcuts are like `"<Primary>s"`. `<Primary>` is Command on macOS and
  Control elsewhere; the others are `<Control>`, `<Shift>`, `<Alt>` and
  `<Meta>`, and keys like `F5`, `Delete` or `Escape`. They work anywhere in
  the window, and the menu shows them next to the item. A window's
  `:shortcuts`, or `(add-shortcut widget "<Primary>f" 'find-text)`, add
  shortcuts without a menu item.
- `(action-enabled bar 'save-file)` greys out the items and disables the
  shortcuts of a handler. `(action-state bar 'toggle-wrap)` reads or sets a
  toggle or radio choice, which calls the handler, as choosing it does.

The menus are in the window, not in the macOS menu bar at the top of the
screen, which needs a GtkApplication.

### Dialogs

```lisp
(choose-file)                                          ; => #p"/Users/me/notes.txt", or NIL
(choose-file :mode :save :name "untitled.txt" :filters '(("Text" "*.txt" "*.md")))
(ask-question "Discard the changes?" :buttons '("Cancel" "Discard") :cancel "Cancel")   ; => "Discard"
(show-message "Saved." :detail "The file is in your home folder.")
(choose-color :initial "#3366cc")                      ; => (0.2d0 0.4d0 0.8d0 1d0)
(choose-font :initial "Sans 12")                       ; => "Serif Italic 14"
```

Each one shows a dialog over the active window (or `:parent`), waits for
the answer, and returns it, or `nil` when the dialog is cancelled. They can
be called from a handler or from the REPL: while they wait, events are
handled as usual.

- `choose-file` has modes `:open`, `:save`, `:folder` and
  `:open-multiple` (a list), and takes `:title`, `:folder` to start in,
  `:name` to suggest for saving, and `:filters`.
- `ask-question` returns the label of the chosen button. `:default` is the
  button Enter chooses (by default the last), and `:cancel` is the label
  returned when the dialog is closed without a choice.
- `choose-color` returns red, green, blue and alpha from 0 to 1; `:alpha t`
  lets the user choose the opacity.
- `choose-font` returns a Pango font description. `(font-css description)`
  turns it into CSS declarations, for `load-css`.

GTK4's dialogs are asynchronous; they need gtk-server-jetmonk with
"Asynchronous calls". `call-async` makes any other asynchronous GTK or GIO
call the same way. [examples/notepad-demo.lisp](examples/notepad-demo.lisp)
uses every dialog, and a menu bar.

### Appearance

```lisp
(load-css ".warning-text { color: #c01c28; }")      ; for all windows
(make-instance 'label :label "Careful" :css-class "warning-text")
```

- `load-css` takes CSS as a string or a `.css` file's pathname and returns
  the style provider; `unload-css` removes it again.
- `add-css-class`, `remove-css-class` and `css-class-p` change and test a
  widget's classes after it was created.
- The toolkit's own style sheet, `*default-css*`, is loaded when GTK-server
  starts (`:default-css nil` to `start-gtk-server` leaves it out). It has
  the classes `big`, `small`, `bold` and `italic`.
- GTK's theme has classes of its own, for example `title-1` to `title-4`,
  `heading`, `dim-label`, `monospace`, `suggested-action`,
  `destructive-action`, `error`, `warning` and `success`.
- `(set-application-icon #p"icon.png")` sets the icon in the macOS Dock,
  after the first window was created.
- Rules inside `@media (prefers-color-scheme: dark) { ... }` apply when GTK is
  dark, and switch when it changes.
- `(save-widget-image window "window.png")` saves a picture of a window or
  widget as GTK draws it, for documentation or checking a layout.

**The macOS look.** On macOS, `start-gtk-server` uses `:look :macos` unless
told otherwise:

- macOS's system font, at its size of 13 points;
- light or dark, following the system's appearance, also when it changes;
- macOS's own close, minimize and zoom buttons in header bars (windows
  without one have macOS's title bar anyway);
- `*macos-css*`, a style sheet over GTK's theme with macOS's blue accent,
  white rounded push buttons, macOS-style text fields, segmented tabs, and
  flat buttons in header bars. `suggested-action` buttons are blue, like a
  macOS default button.

It is an approximation: GTK draws every widget itself, so they behave like
GTK widgets. `:look :gtk` keeps GTK's own Adwaita theme; your `load-css`
rules override `*macos-css*` either way.

### The canvas

```lisp
(asdf:load-system "cl-ez-gtk-server/canvas")

(define-window sketch ()
  ((last-point :initform nil :accessor last-point))
  (:layout (canvas :name pad :size '(600 400)
                   :on-press 'pen-down :on-motion 'pen-move :on-release 'pen-up)))

(define-handler pen-down ((w sketch) canvas &key x y) (setf (last-point w) (cons x y)))
(define-handler pen-up ((w sketch)) (setf (last-point w) nil))
(define-handler pen-move ((w sketch) canvas &key x y)
  (let ((from (last-point w)))
    (when from
      (with-canvas (canvas)                         ; draw with Cairo, then show it
        (cairo:move-to (car from) (cdr from))
        (cairo:line-to x y)
        (cairo:stroke))
      (setf (last-point w) (cons x y)))))
```

- A `canvas` is a picture with pixels drawn in Lisp. GTK-server shares a
  memory mapped buffer with Lisp: Cairo (or your own code, through
  `canvas-pixels`) draws into it at native speed, and `refresh` shows it,
  with three GTK-server calls and one pump however much was drawn.
- `with-canvas` binds `cairo:*context*` to the canvas and refreshes at the
  end. `canvas-context` and `canvas-surface` give Cairo's objects;
  `clear-canvas` fills it with one colour.
- `(animate canvas (lambda (canvas seconds) ...) :fps 60)` draws a frame 60
  times a second in the event loop thread, between events, and refreshes
  after each. It stops when the function returns `:stop`, with
  `stop-animation`, or when the canvas is destroyed.
- The canvas keeps its size in pixels (`:size '(width height)`), so pointer
  coordinates are pixels. A canvas with `:on-key` takes the keyboard focus
  when it is clicked.
- [examples/canvas-demo.lisp](examples/canvas-demo.lisp) has a sketch pad
  and a bouncing ball.

### Batches

```lisp
(with-batch ()
  (dolist (name names)
    (add-child list-box (make-instance 'label :label name :halign :start))))
```

Inside `with-batch`, calls that return nothing (setting properties, adding
children, connecting events) are queued and sent together, which is several
times faster than waiting for each reply: a property set takes about 3 µs
instead of 12. Calls that return a value, like creating a widget or reading a
property, send the queue first and see its effects. Use it for building many
widgets at once, such as a list rebuilt from Lisp data. Errors in queued calls
are reported when the queue is sent, naming the command. The batch needs
gtk-server-jetmonk with "Read commands line by line", and the toolkit as a
whole needs "Definition names with @ tags".

### Calling GTK directly

```lisp
(define-gtk-function window-set-title "gtk_window_set_title" :void
  ((window :widget) (title :string)))
```

- `start-gtk-server` / `stop-gtk-server`, or `with-gtk-server`.
- `define-gtk-function`: a Lisp function for any C function GTK-server can
  call. Types: `:int :long :bool :double :float :string :widget :pointer`,
  `:null` for arguments that are always NULL, `:void` for no result, and
  `:variadic` for functions like `g_object_set`. Arguments of type `:widget`
  accept instances. Definitions are sent to GTK-server automatically; no
  `gtk-server.cfg` is used.
- `raw-gtk`: send any command and get the reply as a string.
- Calls are safe from several threads; `with-gui` keeps a group of calls
  together.
- If GTK-server stops (it ends itself on errors such as an unknown function),
  the next call signals `ezgtk:gtk-server-died`, naming the command.
- `(setf ezgtk:*debug* t)` prints every command and reply.

## Tests

The tests start a real GTK-server; windows are created but never shown. One
test makes GTK-server stop on purpose, which may show its error dialog for a
moment.

```sh
EZGTK_SERVER=/path/to/gtk-server-gtk4 sbcl --non-interactive \
  --eval '(push #p"./" asdf:*central-registry*)' \
  --eval '(asdf:test-system "cl-ez-gtk-server")'
```

`(asdf:test-system "cl-ez-gtk-server/canvas")` runs the canvas tests too.

`EZGTK_SERVER` is only needed if `gtk-server-gtk4` is not on the `PATH`.

## Generated class definitions

[src/generated/gtk-classes.lisp](src/generated/gtk-classes.lisp) describes the
toolkit's GTK classes and their properties: for each property its type, its
getter function, and whether it can be written. It is generated from GTK's
GObject Introspection data (`Gtk-4.0.gir`) and committed, so users need
neither the GIR files nor the generator. The object model (milestone 3) turns
it into classes and accessors.

To regenerate it, for example after changing the class list in
[tools/generator.lisp](tools/generator.lisp) or for a new GTK version:

```sh
sbcl --non-interactive \
  --eval '(push #p"./" asdf:*central-registry*)' \
  --eval '(asdf:load-system "cl-ez-gtk-server/generator")' \
  --eval '(cl-ez-gtk-server/generator:generate)'
```

The generator needs `xmls` and the `.gir` files (MacPorts:
`/opt/local/share/gir-1.0/`; set `EZGTK_GIR_DIRECTORY` if they are elsewhere).
The tests check every generated property against GTK: each getter is called,
and each writable property is changed and read back.

## License

MIT, see [LICENSE](LICENSE). GTK-server itself is GPL, but this toolkit talks
to it as a separate program, so the GPL does not apply to the toolkit or to
applications built with it.
