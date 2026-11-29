# cl-ez-gtk-server: design

A small Common Lisp toolkit for building good-looking GTK4 user interfaces
through [GTK-server](https://github.com/jetmonk/gtk-server-jetmonk), with a
CLOS object model that hides GTK's details.

Status: design, nothing implemented yet. All open decisions are settled; they are
collected in [section 13](#13-open-decisions).

---

## 1. Goals and non-goals

**Goals**

- Describe a window as one nested Lisp form, not as dozens of imperative calls.
- A small, curated set of widgets with good defaults (spacing, margins,
  expansion), so the default result already looks right.
- No GTK in sight for normal use: no handles, enums, `gtk_*` names or C types.
- CLOS throughout: widgets are classes, GTK properties are slots or accessors,
  events are generic functions, windows are application classes with their own
  state.
- An escape hatch to raw GTK for anything the toolkit does not cover.
- Works on macOS (Apple Silicon) and Linux, with SBCL first.

**Non-goals for version 1**

- GTK3 support. Version 1 targets GTK4 only (see [section 12](#12-gtk3)).
- Large lists and tables (`GtkColumnView`), menus (`GMenuModel`), and the
  asynchronous GTK4 dialogs. These come later (see [section 11](#11-later)).
- Drawing inside GTK's draw signal. Custom drawing uses a canvas backed by a
  shared memory buffer instead (see [section 9](#9-canvas)).
- Performance beyond what a request/response protocol allows (about 40,000
  calls per second, see [section 3.6](#36-cost-model)).

## 2. Architecture

```
  application code       (define-window ...), methods on event generic functions
          |
  4. windows & layout    define-window, the layout language, named parts
  3. events              event loop thread, signal -> generic function dispatch
  2. object model        widget classes, properties, creation, containers
  1. connection          gtk-server process, quoting, definitions, locking
          |
     gtk-server-gtk4 -stdin        (separate process)
```

GTK-server runs as a separate process, started with `-stdin`. This matters on
macOS: GTK runs on AppKit, which requires the process's main thread. In a Lisp
process the REPL and worker threads are usually not the main thread, so loading
GTK into Lisp tends to fail. A separate GTK-server owns its main thread, and a
crash there cannot take the Lisp image down.

It needs the gtk-server-jetmonk variant (or upstream with its patches), for:
variadic calls on Apple Silicon (`g_object_set`, `g_object_new`), the fast
parser, `gtk_server_define_variadic`, the mmap buffers and
`gtk_server_macos_icon`.

## 3. Layer 1: connection

### 3.1 Process

`uiop:launch-program` with `:input :stream :output :stream`, running
`gtk-server-gtk4 -stdin`. The program path is configurable
(`*gtk-server-program*`), so macOS users can point it at a binary inside an
application bundle. One connection object holds the process, both streams and a
lock. A special variable `*connection*` holds the current one; version 1
supports one connection at a time.

GTK-server reads a `gtk-server.cfg` from the current directory, the home
directory or `/usr/local/etc` if it finds one, and its `STR_NAME` and
`ENUM_NAME` constants silently replace matching string and integer arguments.
The connection therefore starts GTK-server with its own empty configuration
file (`-cfg=`), so the result never depends on a configuration file.

### 3.2 Protocol

One command per line, one reply line per command. Every command, including
definitions and event waits, gets exactly one reply.

### 3.3 Argument encoding

Lisp values are turned into command text by one generic function,
`encode-argument`, with these rules:

| Lisp value | Sent as |
|---|---|
| string | double-quoted, with `\` and `"` escaped as `\\` and `\"`; newline, tab and return as `\n`, `\t`, `\r` |
| integer | decimal |
| float | decimal with a `.`, never an exponent marker like `1.0d0` (`~F`) |
| `t` / `nil` (as boolean) | `1` / `0` |
| `nil` (as pointer) | `NULL` |
| widget or other wrapped object | its handle, an integer |
| keyword enum value | the integer looked up in the enum table |

The difference between `nil` as false and `nil` as `NULL` comes from the
declared argument type (3.4), not from the value. cl-gtk-server got this wrong:
it sends Lisp's `t` as `T`, which GTK-server reads as 0.

Replies are decoded by the declared return type: integers and handles with
`parse-integer` (a NULL handle becomes `nil`), booleans as `1`/`0`, doubles as
numbers. The connection switches on GTK-server's C string escaping, so string
results come back quoted and escaped, and a newline in a string cannot end a
reply early.

Two limits of GTK-server that the toolkit cannot work around:

- A NULL string result and an empty string look the same, so both come back as
  `""`.
- Double and float results have six decimals (GTK-server prints them with
  `%f`): `0.1234567` comes back as `0.123457`, and `1d-7` as `0.0`. Arguments
  are not affected.

### 3.4 Function definitions on first use

GTK-server only calls functions it has a definition for. Instead of depending
on a `gtk-server.cfg` file, the toolkit sends the definition the first time a
function is used, with `gtk_server_define` (or `gtk_server_define_variadic`).
Function signatures live in the Lisp code:

```lisp
(define-gtk-function box-append "gtk_box_append" :void (:widget :widget))
(define-gtk-function object-set "g_object_set" :void (:widget :string :int :null)
  :variadic 2)
```

`define-gtk-function` defines a Lisp function which, on its first call, sends
the definition, marks it as sent, and from then on just sends the call. Types
map to GTK-server types: `:widget`/`:pointer` to `WIDGET`/`POINTER`, `:string`
to `STRING`, `:int`/`:bool`/`:enum` to `INT`, `:long` to `LONG`, `:double` to
`DOUBLE`, `:null` to `NULL`.

Some functions are called with different argument types at different times, in
particular `g_object_set` and `g_object_get`, depending on the property's type.
The connection remembers the currently active definition of each function and
sends `gtk_server_redefine` only when a call needs a different one. In practice
each property type has its own definition shape, so most calls need no
redefinition.

Note: a separately named alias per shape would avoid redefinitions
entirely, but GTK-server looks functions up by their real C name, so aliases are
not available. Redefining is the only way.

### 3.5 Locking and errors

- All commands go through one function, `call-gtk`, which holds the
  connection's lock while it sends a command and reads the reply. This makes
  calls from several Lisp threads safe. See 6.2 for how this interacts with the
  event loop.
- GTK-server exits on errors, such as a wrong argument count. The connection
  notices end-of-file on the reply stream and signals a Lisp condition,
  `gtk-server-died`, with the last command sent. In debug mode, starting
  GTK-server with `-log=` gives its own log for the condition report.
- A debug switch prints every command and reply.
- **Abandoned calls.** Replies are matched to commands only by their order. If
  a call is left after sending its command but before reading the reply (an
  interrupt such as Ctrl-C at the REPL, or an error), the reply stays unread,
  and every later call would get the reply of the call before it. `call-gtk`
  notices the early exit and marks the connection unsynchronized. The next
  call first resynchronizes: if the command may have been sent only partly,
  it ends it with a newline (GTK-server answers an empty line or a broken
  command with `-1`), then it sends `gtk_server_echo` with a new token and
  skips every reply up to the token. This relies on GTK-server reading one
  command per line (gtk-server-jetmonk, "Read commands line by line"). If the
  abandoned command is still running, for example a long GTK call, the next
  call waits for it to finish.

### 3.6 Cost model

Each call is one round trip: about 11 microseconds from SBCL on an Apple
Silicon Mac, roughly 90,000 calls per second (measured with the connection
tests; from bash it is about 25 microseconds). A form with 100 widgets takes a few thousand calls to build, a few
milliseconds. Per-frame work in animations must stay within a few hundred calls
(see 9).

**Batches.** `with-batch` queues the calls that return nothing (void functions
without output arguments, function definitions, `gtk_server_connect`) and sends
them together, reading the replies afterwards; GTK-server answers each with
`ok`, which is checked. A call that returns a value is appended to the queue
and sent with it, so it costs one round trip however many calls were queued,
and sees their effects. Measured: a batched `gtk_server_echo` costs 1.1 µs, a
property set 3.2 µs instead of 12, a label with four properties 47 µs instead
of 136 (9 commands, one of which returns the new object's handle).

Deadlocks: while a chunk is written, GTK-server may write replies nobody reads
yet. Lisp's writes cannot block if a chunk fits in the pipe to GTK-server, and
the pipe is empty when a chunk starts, because the previous chunk's replies were
all read. So chunks hold at most `*batch-chunk-bytes*` (4 KB, the smallest pipe
size on Linux) of command text, and a longer command is sent on its own: then
GTK-server is busy reading it and writes nothing until it is complete. Reply
sizes do not matter.

Errors in queued commands appear when the queue is sent and name the command.
The commands after it in the same chunk have run already; later chunks are not
sent. Replies left unread by the error are skipped by resynchronization (3.5).

**Tagged definitions.** GTK-server keeps one definition per name, and used the
name as the C function to call, so setting properties of different types
(string, int, boolean) meant redefining `g_object_set` each time the type
changed: an extra command, and outside a batch an extra round trip.
gtk-server-jetmonk accepts names with an `@` tag ("Definition names with @
tags"): `g_object_set@int` and `g_object_set@string` are separate definitions of
the same C function. The object model uses `g_object_set@<type>`,
`g_object_get@<output type>` and `g_object_new@<types>` (`tagged-name`), so
each is defined once per connection. This took a property set from 20 to 12 µs
one at a time, and from 5.2 to 3.2 µs in a batch.

## 4. Layer 2: object model

### 4.1 Classes

Each toolkit widget is a CLOS class. The hierarchy follows GTK's, so properties
declared on a superclass are inherited as in GTK:

```
gtk-object                  any wrapped GObject: handle, generic property access
  widget                    visible, sensitive, tooltip, margins, expand, css classes
    window                  title, default size, child
    box                     orientation, spacing; row and column are boxes
    grid
    label                   text, wrap, alignment
    button                  label
      toggle-button
    check                   label, active
    switch                  active
    entry                   text, placeholder
    text-view               text (multi-line)
    scale (slider)          value, range, step
    spin                    value, range, step, digits
    drop-down (choice)      items, selected
    progress                fraction, text
    picture                 image file or texture
      canvas                backed by a mmap buffer, see 9
    list-view               a list of strings, items, selected
    list-box                rows of any widgets, selected, selected-child
    column-view             a sortable table, rows, cell, selected-row, sort-by
    menu-bar, menu-button   menus from lists, see 11
    notebook                tabs: add-child :tab, current-child, tab-label
    paned, expander         two resizable panes; a child shown or hidden
    header-bar              the window's title bar: add-child :pack, (:header-bar ...)
    calendar                date as (year month day)
    image, spinner, link-button, search-entry, password-entry, level-bar
    scrolled                one child, with scroll bars
    frame                   one child, with a border and a label
    separator
```

### 4.2 Defining classes

Classes are defined with a macro that knows about GTK properties:

```lisp
(define-gtk-class button (widget)
  ((label :property "label" :type :string))
  (:gtk-type "GtkButton"))
```

This expands to an ordinary `defclass` plus a reader and a writer method per
property: `(label b)` sends `g_object_get`, `(setf (label b) "OK")` sends
`g_object_set`. Ordinary slots without `:property` are plain Lisp slots, for
the application's own state. The macro also records each class's properties
(Lisp name, GTK name, type) in a table, for `describe`, documentation and
checking initargs.

**Decided: macro-generated accessors, no metaclass.** The reasons:

- User subclasses are plain `defclass`: `(defclass my-button (button) ...)`
  needs nothing special, and toolkit classes mix freely with classes from other
  libraries. With a metaclass, every subclass would need
  `(:metaclass gtk-class)`.
- Creation order stays simple: the generated `initialize-instance :after`
  method creates the GTK object first and then sends the property initargs.
  With a metaclass, `shared-initialize` would write property slots before the
  GTK object exists.
- Looking at an object (inspector, `describe`, libraries that copy objects
  through `slot-value`) does not talk to GTK-server, and does not fail when it
  has died.
- Plain CLOS: no `closer-mop`, no `slot-value-using-class`, readable
  `macroexpand` output, the same behavior on every implementation.
- Every property access is a visible function call, and so is its round trip.

The cost: properties are reached through accessors only. `slot-value` and
`with-slots` do not see them; `with-accessors` does.

**Rule for applications: use accessors for properties, never `slot-value`.**
Accessors behave the same under a macro or a metaclass, so code that follows
this rule would keep working if a metaclass were added later.

### 4.3 Properties

Properties are read from GTK every time, not cached in Lisp. Values the user
changes, like the text in an entry, are therefore always current. A read costs
one round trip.

**Writing** uses `g_object_set`, which covers almost every widget setting,
because GTK widgets expose their state as named GObject properties.
`g_object_set` copies the value it is given, so writing leaks nothing. A generic
`(setf (property object "name") value)` writes any property, with the type from
the class's declaration or given explicitly.

**Reading** uses the property's own getter function whenever it has one, for
every type: `gtk_label_get_label`, `gtk_editable_get_text`,
`gtk_widget_get_margin_start`, `gtk_window_get_child`, and so on. A property
declaration names its getter, and the macro generates the reader with it:

```lisp
(define-gtk-class entry (widget)
  ((text :property "text" :type :string :getter "gtk_editable_get_text")))
```

A getter returns its value directly, as the function's result, which GTK-server
sends back in full. For strings and objects these getters return a pointer into
the widget's own data ("transfer none"), which the caller must not free.

When a getter's C result type differs from the type used to set the property,
the declaration says so with `:getter-type`. This happens for `float`
properties such as `xalign`: `g_object_set` needs the value as a double (values
in a variable argument list are promoted), but `gtk_label_get_xalign` returns
a C float, which must be read as `:float`.

Numbers, booleans and enums without a getter function are read with
`g_object_get`; their values fit in GTK-server's reply (see below). Strings and
objects without a getter (in version 1 only some `GtkEntry` icon properties,
whose getters take the icon position as a second argument) get a hand-written
reader instead.

**Why not `g_object_get` for strings and objects:** through GTK-server it has
two problems.

1. Truncation. A string from `g_object_get` comes back through an output
   argument (`PTR_STRING`), and GTK-server prints output arguments into a
   32-byte buffer (`MAX_DIG` in `Return_Pointer_Args`, deliberately, according
   to its source comment). Strings longer than 31 characters come back cut off.
2. A leak. For string properties, `g_object_get` returns a newly allocated copy
   that the caller must free, and GTK-server never frees `PTR_STRING` results.
   For object properties it returns a new reference, so the object's reference
   count leaks instead.

Getter functions have neither problem, cost the same single round trip, and
exist for practically every string and object property of the widgets in
version 1.

**Functions that return newly allocated strings** ("transfer full", like
`gtk_text_buffer_get_text`, needed for multi-line text) leak even as a return
value, because GTK-server does not free returned strings either. For these,
the toolkit reads the text and then frees the original with `g_free`. As built
(`take-string`): the function is called with result type `POINTER`, the
pointer is turned into a `STRING` result with `g_strstr_len (p, -1, "")`,
which returns its first argument, and then freed. Text views read their text
this way, with two `GtkTextIter`s in memory from `g_malloc0`.

**Where property types and getters come from**

Every property the toolkit exposes needs a type, because `g_object_set` is
variadic: GTK-server must be told how to pass the value (`INT` for integers,
booleans, enums and flags, `LONG` for 64-bit integers, `DOUBLE` for doubles and
floats, `STRING`, `WIDGET`/`POINTER` for objects). A value passed as the wrong
type arrives as garbage, without an error. Strings and objects also need their
getter function.

**Decided: generated from GObject Introspection data, with run-time lookup as
a later addition.**

- **Generated (version 1).** GTK installs a machine-readable description of
  all its classes, `Gtk-4.0.gir` (on macOS with MacPorts in
  `/opt/local/share/gir-1.0/`; on Linux in the distribution's GTK4
  introspection package). For GTK 4.22 it describes 269 classes with 1,303
  properties. A generator, run at development time, reads it and writes the
  `define-gtk-class` forms with each property's exact type. The generated file
  is part of the project, so users need neither the GIR file nor the generator,
  and regenerating for a new GTK version is one command.
- **Getters.** Few properties name their getter explicitly in the GIR file (17
  in GTK 4.22), so the generator follows GTK's naming convention: property
  `label` of `GtkLabel` has `gtk_label_get_label`, property `text` of
  `GtkEditable` has `gtk_editable_get_text`. It checks that the method exists
  in the GIR file, and a short list covers the exceptions. The GIR file also
  records whether the caller must free a getter's result
  (`transfer-ownership`), which tells the reader whether to free it (see
  above).
- **Hand-written declarations** remain possible: `define-gtk-class` accepts
  `:type` and `:getter` directly, for an application's own classes and anything
  the generator misses.
- **Run-time lookup (later).** For the generic escape hatch
  `(property object "name")` on GTK objects the toolkit does not wrap, the type
  can be asked from GObject when a property is first used:
  `g_type_class_ref`, then `g_object_class_find_property`, then the type of the
  property's default value (`g_param_spec_get_default_value`; a `GValue` starts
  with its type, read with `gtk_server_unpack_from_pointer`), reduced with
  `g_type_fundamental`. About five round trips once per property, then cached.
  It finds types but not getters, so it suits numbers, booleans and enums, and
  writing; reading strings and objects through it still needs a known getter.

This is also where cl-gtk-server fell short: it generated Lisp functions from
GTK's headers, but without the types GTK-server needs.

### 4.4 Creating widgets

`(make-instance 'button :label "Greet")` runs an `initialize-instance :after`
method that:

1. gets the class's `GType` from its `get_type` function (`gtk_button_get_type`),
   once per GTK-server process;
2. creates the object with `g_object_new`, passing the construct-only property
   initargs (like `:css-name`), which GTK accepts only at creation;
3. stores the handle and registers the instance in the handle table (4.6);
4. sets the other property initargs with `g_object_set`, in the order given.

Setting most properties after creation keeps `g_object_new` to few
definitions and costs one call per property. Each class declares its property
initargs (through an `initialize-instance :before` method), so a misspelled
initarg is still an error. Abstract classes such as `widget` cannot be
created.

An application's own subclass is a plain `defclass`, like
`(defclass counted-label (label) ((clicks :initform 0)))`; it creates the
nearest GTK class among its superclasses.

The GTK property `name` (the widget name used by CSS) has the accessor and
initarg `widget-name`, because `:name` is the layout's own initarg for naming
parts (5.1).

### 4.5 Containers

`(add-child container child &key ...)` is a generic function with a method per
container class: `gtk_window_set_child` for windows (replacing an existing
child), `gtk_box_append` for boxes, `gtk_grid_attach` with `:column :row
:width :height` for grids (the default row is the next free one).
`(remove-child container child)` is the reverse. Every object has a `children`
list and a `container`, so the widget tree is visible from Lisp; GTK's own
read-only `parent` property gives the same answer.

GTK4 frees a widget when its last reference goes. A new widget's reference is
"floating" and is taken over by the container it is added to, and removing it
from the container drops that reference. `remove-child` therefore takes a
reference of its own first, so a removed widget stays usable and can be added
elsewhere; `add-child` and `destroy` give it back.

### 4.6 Handles and lifetime

- Each connection maps GTK-server handles to instances, so objects GTK returns
  (a widget's `parent`, a window's `child`, later the source of an event) come
  back as the same Lisp instances. A handle the toolkit did not create, like one
  from a raw GTK call, is wrapped in a new instance of the nearest class it
  knows, found by walking up the object's GType (`g_type_name_from_instance`,
  `g_type_parent`). `find-object` does this.
- `(destroy object)` destroys a GTK object: a window with
  `gtk_window_destroy`; a widget by removing it from its container and
  dropping the last reference (or sinking its floating reference if it was
  never added). The instance and everything it contained are forgotten; using
  them afterwards is an error.
- `print-object` shows the class and the handle, or that the object was
  destroyed. Showing the `:name` comes with milestone 5.

## 5. Layer 3 and 4: windows and the layout language

### 5.1 define-window

A window class is defined together with its layout, in the spirit of CLIM's
`define-application-frame`:

```lisp
(define-window greeter ()
  ((greetings :initform 0 :accessor greetings))   ; application state: ordinary slots
  (:title "Greeter")
  (:default-size 360 140)
  (:layout
    (column
      (row "Name:" (entry :name name :expand t :on-activate 'greet))
      (button :label "Greet" :on-click 'greet)
      (label :name result))))

(define-handler greet ((w greeter))
  (incf (greetings w))
  (setf (label (result w))
        (format nil "Hello, ~a! (#~a)" (text (name w)) (greetings w))))

(open-window 'greeter)
```

- `define-window` defines a subclass of `window` (or of the given
  superclasses), with the given slots plus one slot and reader per `:name`d
  part. Options other than `:layout`, `:default-size` and `:documentation`
  are default initargs, like `(:title "Greeter")`.
- The layout is compiled by the macro into a `build-layout` method, which runs
  from `initialize-instance` when an instance is created. Each form
  `(class-name initargs... children...)` becomes `make-instance` plus
  `add-child`. A subclass without a `:layout` inherits its superclass's.
- Handlers given as `:on-...` initargs are called with the window, the widget
  and the event data, see 5.3. A symbol names a handler defined with
  `define-handler`, so the handler can be redefined while the window is open.
- Every window instance is independent: two greeters have their own state.
- `open-window` creates the window and shows it.

### 5.2 Layout forms

- `row` and `column` are horizontal and vertical boxes with a spacing of 6.
  The outermost container gets a margin of 12 unless it has its own `:margin`.
- A string is a label, aligned at the start.
- `grid` takes children with `:column`, `:row`, `:width` and `:height`; these
  keys place the child and are not initargs.
- Class names are looked up in the application's package first, then in
  `ezgtk`, so `(label ...)` works without importing and an application's own
  widget classes can be used in a layout.
- Toolkit initargs on every widget, besides its GTK properties: `:name`,
  `:margin` (all four sides), `:expand` (`hexpand` and `vexpand`) and
  `:css-class` (a string or a list of strings). GTK properties such as
  `:halign`, `:hexpand`, `:margin-top`, `:sensitive` or `:tooltip-text` are
  ordinary initargs.

### 5.3 Handlers

**Decided:** a handler is called with the window, then the widget that fired
the event, then the event data as keyword arguments:

```lisp
(handler window widget &key ...)
```

- **Window first**, because the application's state and named parts live on
  the window. Handlers are usually methods specialized on the application's
  window class, so CLOS dispatch lands where the state is, and windows of
  different classes can have different methods for the same handler name.
- **The widget second**, because a handler shared by several widgets needs to
  know which one fired, like the digit buttons of a calculator.
- **Event data as keywords**, because each signal has its own: `:x :y
  :button` for pointer events, `:key :modifiers` for keys, `:value` for
  sliders. New data can be added later without breaking existing handlers.

`define-handler` writes the parts a handler does not use, so most handlers
stay short:

```lisp
(define-handler greet ((w greeter))
  ...)
;; expands to
(defmethod greet ((w greeter) widget &key &allow-other-keys)
  (declare (ignorable widget))
  ...)

(define-handler digit ((w calculator) button)          ; uses the widget
  (append-digit w (label button)))

(define-handler paint ((w sketch) canvas &key x y)     ; uses event data
  (draw-dot w x y))
```

`define-handler` also creates the generic function if it does not exist yet.
Any function with the same lambda list works as a handler too, including a
plain `lambda`.

Rejected alternatives:

- Window only: shared handlers cannot tell which widget fired, and event data
  has no place.
- Widget only: every handler would start by looking up its window, and
  application logic could not be specialized on the window class.
- Choosing the arguments by inspecting the handler: guesswork that depends on
  lambda lists and existing methods, with confusing errors when it guesses
  wrong.
- Special variables like `*window*` and `*widget*` bound during the call:
  short, but they hide the data flow and are lost when work moves to another
  thread.

## 6. Events

### 6.1 Signals become generic functions

The toolkit defines one generic function per supported signal: `clicked`,
`activated`, `changed`, `toggled`, `value-changed`, `close-requested`, and for
canvases `pointer-pressed`, `pointer-moved`, `key-pressed`.

```lisp
(defgeneric clicked (widget &key &allow-other-keys))
(defmethod clicked ((b button) &rest event-data)   ; default method: run the :on-click handler
  (apply #'run-handler b :on-click event-data))     ; calls (handler window b event-data...)

(defclass quit-button (button) ())        ; or subclass and specialize
(defmethod clicked ((b quit-button)) (quit-application))
```

Both styles work: closures through `:on-...` initargs for quick code, methods
on subclasses for structure. `:before`, `:after` and `:around` methods give
logging, validation or undo for free.

Signals are connected only when needed: when a handler is given, or when the
instance's class has a non-default method for the signal's generic function.
Unconnected signals cost nothing.

Signal arguments (mouse position, key code) are read with
`gtk_server_callback_value` inside the dispatch and passed as keyword arguments
to the generic function, and from there to the handler (5.3).

There are two layers, each with its natural receiver: the event generic
functions receive the widget, for behavior that belongs to a widget subclass;
handlers receive the window first, for behavior that belongs to the
application.

### 6.2 The event loop and threads

**Decided: polling, with pumping separated from dispatching.**

The protocol has a single request/response channel. A blocking
`gtk_server_callback wait` would occupy it until the user does something,
possibly for minutes, so no other thread could send a command. The event loop
therefore never blocks in GTK-server. Two operations replace it:

- **Pump:** run GTK's main loop once with `gtk_server_callback update`, which
  returns at once, and put any event it reports into an event queue in Lisp.
  Any thread may pump, while holding the connection's lock.
- **Dispatch:** take events from the queue, look up the instance and the
  generic function, and call it. Only the event loop thread dispatches, so
  handlers always run in the event loop thread.

The event loop thread repeats: pump, dispatch, release the lock, sleep for the
poll interval (10 ms by default).

Consequences:

- Any thread can call GTK-server directly: the REPL, a worker computing a plot,
  a drawing thread. `call-gtk` takes the lock, sends the command and reads the
  reply. At worst it waits for one pump, about 25 microseconds. Nothing is
  forwarded between threads, and there is no per-call delay.
- Events are handled at most one poll interval after they happen, 10 ms by
  default, which is not noticeable in a GUI.
- Polling costs a little CPU when idle: 100 pumps per second at about 25
  microseconds each, roughly 0.25% of one core.
- The lock is recursive. The event loop holds it for the whole duration of a
  handler, so a handler's sequence of calls is never interleaved with calls
  from other threads. Other threads use `(with-gui ...)` to keep a block of
  calls together in the same way.
- GTK itself always runs in GTK-server's main thread; Lisp threads only send
  text. There are no GTK thread-safety issues on the Lisp side.

Rule for applications: **handlers must not block**. A long computation goes to
a worker thread, which updates the GUI directly when it is done. A handler that
waits for such a worker while the worker waits for the lock would deadlock.

Rejected alternatives:

- Blocking `wait` with a GTK-server timer waking the loop every 20 ms, and calls
  from other threads queued for the loop thread: every call from another thread
  waits up to one tick, so a REPL expression with 50 calls takes up to a second,
  and a handler waiting for a worker that makes a GUI call deadlocks.
- Blocking `wait`, and an error for calls from other threads: explicit, but
  awkward at the REPL, where poking at a live GUI is most useful.

`run` starts the loop in the current thread instead, for scripts.

### 6.3 Events as built, and GTK-server's limits

Version 1 has these events:

| Initarg | Generic function | Widgets and GTK signal |
|---|---|---|
| `:on-click` | `clicked` | `button` (and `toggle-button`): `clicked` |
| `:on-activate` | `activated` | `entry`, `spin`: `activate` |
| `:on-toggle` | `toggled` | `toggle-button`, `check`: `toggled`; `switch`: `state-set` |
| `:on-change` | `changed` | `entry`: `changed`; `spin`, `scale`: `value-changed`; `drop-down`: `notify::selected` |
| `:on-close` | `close-requested` | `window`: `close-request` |
| `:on-press`, `:on-release` | `pointer-pressed`, `pointer-released` | any widget: `pressed`, `released` of a `GtkGestureClick` (all buttons) |
| `:on-motion` | `pointer-moved` | any widget: `motion` of a `GtkEventControllerMotion` |
| `:on-scroll` | `pointer-scrolled` | any widget: `scroll` of a `GtkEventControllerScroll` |
| `:on-key` | `key-pressed` | any widget: `key-pressed` of a `GtkEventControllerKey` |

Pointer and key events come from event controllers, which the toolkit adds to
the widget when the event is first connected (`controllers` slot). Their data
is read while pumping, right after GTK-server reports the event, because it
keeps only the data of the event reported last: `gtk_server_mouse 0/1/2/3`
for position, button and scroll direction, `gtk_server_key` for the key and
`gtk_server_state` for the modifiers. The key becomes a character
(`gdk_keyval_to_unicode`) or a keyword from its name (`gdk_keyval_name`).

A signal is connected with `gtk_server_connect <handle> <signal> <text>`, where
the text names the object and the event (`ezgtk-<handle>-click`); pumping maps
the text GTK-server reports back to the object and the generic function.

Limits of GTK-server found while building this, and how the toolkit deals with
them:

- **One event per command** (fixed in gtk-server-jetmonk). GTK-server kept
  only the last event (its `Current_Object`). Signals fire during the command
  that causes them, so when one command caused several signals, only the last
  was reported; events the program caused itself could be lost. The
  gtk-server-jetmonk variant now queues events and reports them all, in order.
  With an older GTK-server the user's own events are still all reported, as
  they arrive one per main loop iteration.
- **No detailed signals** (fixed in gtk-server-jetmonk). GTK-server looked
  signal names up with `g_signal_lookup`, which rejects detailed names like
  `notify::selected`, and ended with an error. gtk-server-jetmonk uses
  `g_signal_parse_name`, so any property change can be an event; the
  drop-down's `:on-change` is `notify::selected`. The switch uses
  `state-set`, which works with every GTK-server.
- **No GTK4 pointer and key events** (fixed in gtk-server-jetmonk). GTK-server
  handled mouse and keys through `button-press-event` and `key-press-event`,
  which GTK4 does not have. The controllers' signals pass coordinates as
  doubles, which its generic callbacks cannot receive (on arm64 they arrive in
  floating point registers). gtk-server-jetmonk gives these signals callbacks
  of their own.
- **Signal results are fixed.** GTK-server answers a signal in C, before Lisp
  sees it. For signals with a boolean result the toolkit asks GTK-server to
  answer FALSE (the optional fourth argument of `gtk_server_connect`), so GTK
  carries on with its default behavior: a window closes, a switch switches. A
  handler cannot change that; a close handler cannot keep the window open.
- **Closing a window.** GTK destroys a closed window right after
  `close-request`, in the same main loop iteration, so with an older
  GTK-server connecting `destroy` as well would lose `close-request` (first
  limit). Instead every window's
  `close-request` is connected, and after its handler has run the window and
  everything in it are forgotten, unless the window has `hide-on-close` set,
  in which case GTK only hides it.

## 7. Appearance

- Good defaults: spacing and margins on boxes and windows, so a plain layout
  does not look cramped.
- CSS: GTK4 is styled with CSS through a `GtkCssProvider`. The toolkit ships a
  small default style sheet and offers `(load-css "...")` for an application's
  own. `:css-class` on any widget connects the two.
- Dark mode follows the system where GTK supports it.

As built: `load-css` (a string or a pathname) adds a `GtkCssProvider` for the
default display at application priority and returns it; `unload-css` removes
it. `*default-css*` is loaded when GTK-server starts and only adds the classes
`big`, `small`, `bold` and `italic`, because GTK's own theme already has
classes for headings, dimmed text, buttons and states. Styles are applied by
GTK's main loop, so they show up at the next pump. The toolkit does nothing
for dark mode.
- On macOS, `(set-application-icon #p"icon.png")` uses
  `gtk_server_macos_icon`.

## 8. Escape hatch

- `gtk-object` wraps any GObject handle, so results of raw calls can be used
  with the generic property functions.
- `define-gtk-function` is public, so applications can define and call any GTK,
  GDK, Pango or GLib function they need.
- `(raw-gtk "command" args...)` sends a command as is.

## 9. Canvas

`canvas` is a picture backed by a GTK-server mmap buffer:

1. GTK-server creates the buffer (`gtk_server_mmap_create`) and reports the
   file's path.
2. The Lisp process maps the same file into its own memory (`sb-posix:mmap`,
   or CFFI) and draws into it with `cl-cairo2`, or writes pixels directly.
3. `(refresh canvas)` sends one `gtk_server_mmap_texture ... BGRA_PREMULTIPLIED`,
   shows the texture and releases the previous one.

Drawing happens at full native speed inside Lisp; only the refresh is a GTK-server
call. Measured with a bash client: a 512x512 canvas reaches 140 frames per
second through mmap, against 10 with BASE64. Pointer and key events on the
canvas come back through the event generic functions, with coordinates.

A server-side variant, drawing with GTK-server's own Cairo calls, needs no
mapping in Lisp but costs one round trip per drawing call (about 600 per frame
at 60 frames per second). Both can share the same buffer.

As built:

- `(make-instance 'canvas :size '(w h))` creates the buffer, maps it with
  `open` and `mmap` through cffi, and makes a Cairo image surface (ARGB32,
  stride `4w`) and a context on it. The canvas is a `picture` with
  `:can-shrink nil` and centered, so the widget has the picture's size and
  pointer coordinates are pixels. At a display scale of 2 the picture is
  scaled up.
- `refresh`: `cairo_surface_flush`, `gtk_server_mmap_texture`,
  `gtk_picture_set_paintable`, `g_object_unref` (the picture keeps its own
  reference, so there is no previous texture to release), and a pump.
- When the canvas's GTK object goes, also with its window, the generic
  function `object-forgotten` frees the Cairo objects, unmaps the buffer and
  frees it in GTK-server.
- Pointer and key events are not canvas-specific: every widget has them
  (6.3). A canvas with `:on-key` is made focusable and grabs the focus when
  pressed, which a picture does not do by itself.

### 9.1 Animation

GTK draws only while its main loop runs, and GTK-server runs the main loop only
inside `gtk_server_callback`. A new texture therefore reaches the screen at the
next pump, not when it is set. With the regular 10 ms poll alone, frames would
appear up to 10 ms late and at uneven moments, and frames refreshed faster than
the poll rate would be dropped. So:

- `refresh` ends with one pump (6.2): each frame reaches the screen at once.
  Events collected by that pump go to the event queue and are dispatched by the
  event loop thread as usual.
- A frame costs three calls (texture, set it on the picture, release the
  previous texture) plus the pump. At 60 frames per second that is about 5 ms
  of channel time per second, so animation hardly delays event handling.
- GTK-server does not report the display's refresh, so a drawing loop paces
  itself, for example to 60 frames per second. Because the texture call copies
  the pixels, running faster or slower than the display is harmless: GTK shows
  the latest frame.
- If one thread draws while another refreshes, the copy can catch a half-drawn
  frame. Drawing and refreshing in the same thread, one after the other, avoids
  this. Otherwise use two frames in one buffer and alternate between them, with
  the offset argument of `gtk_server_mmap_texture`.

Two ways to run an animation:

- **A drawing thread:** draws, refreshes, sleeps, repeats. Suits heavy drawing,
  which then does not delay event handling.
- **`(animate canvas function :fps 60)`:** runs the drawing inside the event
  loop thread. Each iteration pumps, dispatches, and draws and refreshes when a
  frame is due. Everything happens in one thread, in a predictable order, with
  no competition for the lock. Event handling waits while a frame is drawn, so
  drawing must take well under a frame's time.

As built, `animate` adds a loop task (`add-loop-task`): a function that
`process-events` calls after dispatching, which returns the seconds until it
is due again. The event loop sleeps until the next task is due when that is
sooner than `*poll-interval*`. The function gets the canvas and the seconds
since the animation started, with `cairo:*context*` bound; the connection's
lock is held for the whole frame, so the canvas cannot be destroyed in the
middle of it. A frame that is late by more than a period does not cause a burst
of frames to catch up. An error in the function is printed and stops the
animation.

## 10. Packaging

- **Decided:** ASDF system `cl-ez-gtk-server`, package `cl-ez-gtk-server`
  with the nickname `ezgtk`, so applications write `ezgtk:define-window`.
- Dependencies of the core, kept to widely used libraries and free of C
  libraries: `uiop` (comes with ASDF) and `bordeaux-threads` (lock, event loop
  thread). No test framework: the tests use a small harness of their own.
- **Decided:** the canvas is a separate system, `cl-ez-gtk-server/canvas`, so
  the core has no C dependencies. It depends on `cl-cairo2` and `cffi` (for
  `mmap`), and adds its symbols (`canvas`, `refresh`, `animate`) to
  the same package, so they are `ezgtk:canvas` and so on once it is loaded.
- The GIR generator (4.3) is a development tool in the repository, not part of
  either system. It needs an XML parser; users never load it.
- Implementations: SBCL first, then CCL and ECL. Nothing implementation-specific
  outside the process and mmap code.

## 11. Later

- Lists and tables. **Lists of strings are done:** `list-view` avoids the
  factory callbacks, which GTK-server cannot answer from Lisp in time, with a
  `GtkBuilderListItemFactory`. Its template binds each row's label to the
  item's string (a `GtkStringObject` in a `GtkStringList`), so GTK fills the
  rows itself. The model is wrapped in a `GtkSingleSelection` (no autoselect),
  whose `notify::selected` is the `:on-change` event. Rows of several columns
  (`GtkColumnView`) or with more than text need a template per column and items
  with several properties, which a `GtkStringList` cannot hold. **Tables are
  done too:** gtk-server-jetmonk has an item type, `GtkServerRow`, with an id and
  16 values, each readable as a string, boolean and double (`c0`, `b0`, `d0`
  ...). `column-view` keeps them in a `GListStore` inside a `GtkSortListModel`
  (with the view's sorter) inside a `GtkSingleSelection`. Each column's
  template binds one property; its sorter is a `GtkStringSorter` or
  `GtkNumericSorter` on a property expression, so sorting needs no callbacks
  either. A row's id is its index in the Lisp copy of the rows, which also
  holds values the columns do not show. Positions on screen change with the
  sorting, so the toolkit converts them to ids (`gtk_server_row_id`). Cells are
  display only: bindings go from the item to the widget, and a template's
  widgets cannot report to Lisp. **Rows of any widgets are done:** `list-box` is a
  `GtkListBox`, whose rows are real widgets made by Lisp, so they can hold
  buttons and check boxes with their own events. It is not virtual (a few
  hundred rows), but needs no callbacks. The toolkit hides the
  `GtkListBoxRow`s: `children` are the widgets added, and `row-activated`
  reports the row's index and child (`gtk_server_callback_value 1 POINTER`).
  Sorting and filtering need callbacks and are left out.
- Menus and keyboard shortcuts, through `GMenuModel` and actions. **Done:**
  `menu-bar` (`GtkPopoverMenuBar`) and `menu-button` take a `:menu` list,
  built into a `GMenu` whose items name `GSimpleAction`s. Each widget with
  menus or shortcuts has its own action group, `ezgtk`, with one action per
  handler, so it needs no window or `GtkApplication`; shortcuts go in a
  `GtkShortcutController` of global scope on the same widget, as named actions,
  so they work anywhere in the window. Toggle and radio items are stateful
  actions: with no `activate` handler connected, GIO toggles them or sets them
  to the item's target, and the toolkit connects to `notify::state` instead,
  so a handler gets the new state. Actions are Lisp objects (`menu-action`)
  and dispatched like other events. The macOS global menu bar would need a
  `GtkApplication` and is left out.
- Dialogs: file chooser, message, colour, font. **Done**, as blocking functions
  (`choose-file`, `ask-question`, `show-message`, `choose-color`,
  `choose-font`). GTK4's dialogs report to a `GAsyncReadyCallback`;
  gtk-server-jetmonk's `gtk_server_async` provides one, which reports the end
  of the call like a signal, with the `GAsyncResult` as its first value.
  `call-async` registers the key, starts the call, and runs `process-events`
  until the result arrives, so a dialog can wait inside a handler (a nested
  event loop, as in GTK's own modal dialogs) or in any thread. The pump hands
  async results straight to the waiter instead of queueing them as events.
  The tests end dialogs through a `GCancellable` cancelled while they are
  shown; one cancelled beforehand does not end them, because the dialogs only
  listen for its `cancelled` signal.
- Data binding beyond the `:after` method pattern, if it proves necessary.
- **A macOS look (done):** `start-gtk-server :look :macos`, the default on
  macOS. GTK 4 draws its own widgets, so this is a layer: the system font at
  13 pt through `gtk-font-name`, light and dark from gtk-server-jetmonk's
  `gtk_server_macos_appearance` (which keeps `gtk-interface-color-scheme` in
  step with `NSApp.effectiveAppearance`), native window buttons in header bars
  (`use-native-controls`), and `*macos-css*` at settings priority, using CSS
  variables and `prefers-color-scheme`. Every style provider's
  `prefers-color-scheme` is bound to the setting, because GTK keeps only its
  own theme in step. The macOS menu bar at the top of the screen would need a
  `GtkApplication` and is left for later.

## 12. GTK3

Version 1 targets GTK4 only: it is what macOS users get, GTK3 is in
maintenance, and supporting one version halves the work. The design keeps GTK3
possible: containers (`add-child`), window signals (`close-request` versus
`delete-event`) and visibility are the main differences, and all of them sit
behind generic functions.

## 13. Open decisions

| # | Question | Leaning |
|---|---|---|
| 1 | Property access: macro-generated accessors or a metaclass (`closer-mop`) | **Decided:** macro-generated accessors (4.2) |
| 2 | Property types and getters | **Decided:** generated from `Gtk-4.0.gir`; run-time lookup later, for the escape hatch (4.3) |
| 3 | Reading strings and objects: `g_object_get` or getter functions | **Decided:** getter functions (4.3) |
| 4 | Handler calling convention | **Decided:** window, widget, event data as keywords, with `define-handler` (5.3) |
| 5 | Calls from other threads | **Decided:** polling, pump separate from dispatch, recursive lock (6.2, 9.1) |
| 6 | Canvas in the core or a separate system | **Decided:** separate system `cl-ez-gtk-server/canvas` (10) |
| 7 | Package nickname | **Decided:** `ezgtk` (10) |

## 14. First milestones

1. Connection: process, encoding, `define-gtk-function`, locking, error
   condition. Test: define and call `gtk_window_new`, read back a title.
2. GIR generator: read `Gtk-4.0.gir` and write `define-gtk-class` forms with
   property types and getters, for the version 1 classes. Test: the generated
   forms agree with GTK for a sample of properties, read back after setting.
3. Object model: `gtk-object`, `widget`, `window`, `box`, `label`, `button`,
   `entry`, with properties and `add-child`.
4. Events: pump and dispatch, the event loop thread, `clicked` and
   `activated`, `:on-...` handlers and `define-handler`.
5. `define-window` and the greeter example running on macOS and Linux.
   (Done on macOS; Linux not tried yet.)
6. Remaining version 1 widgets and CSS. (Done: `text`, `items`,
   `selected-text`, the value range of scales and spin buttons, `filename`,
   and the containers `scrolled` and `frame`; `separator`; `load-css`.)
7. The canvas system, with `refresh` and `animate`. (Done, with pointer and
   key events on every widget.)
