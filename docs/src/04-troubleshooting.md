# Troubleshooting

Problems are listed by what is seen: an error message, or a window that
behaves unexpectedly. Each entry gives the usual causes and what to do.

## Error messages

### Couldn't execute "gtk-server-gtk4": No such file or directory

GTK-server is not on the `PATH` of the Lisp process. Install it as described in
"Getting started", or give its full path:

```{.lisp .norun}
(setf *gtk-server-program* "/usr/local/bin/gtk-server-gtk4")
```

A Lisp started from a graphical application, such as an editor started from
the Dock on macOS, may have a shorter `PATH` than a terminal; the full path
avoids that.

### No GTK-server is running. Call START-GTK-SERVER or use WITH-GTK-SERVER.

A widget was created, or GTK called, before `start-gtk-server`, or after
`stop-gtk-server`. Start it first. In a program that runs in several threads,
`*connection*` is the current connection; a new thread gets the global value,
which `start-gtk-server` sets.

### Unexpected reply from GTK-server: "-1" to the command …

GTK-server did not know the command. The usual cause is an older GTK-server
than the toolkit expects: commands whose names begin with `gtk_server_`, like
`gtk_server_row_append` or `gtk_server_async`, are additions of
gtk-server-jetmonk, and some are recent. Rebuild and install the current
version, then restart GTK-server (`stop-gtk-server`, `start-gtk-server`).

When several are installed, the first one on the `PATH` is used:

```sh
which -a gtk-server-gtk4
```

### GTK-server stopped with exit code … after the command …

GTK-server ends itself on some errors in a command, for example a C function
that is not in the GTK libraries, or a wrong number of arguments. The message
shows the command and GTK-server's own error output. With functions called
through `gtk-call` or `define-gtk-function`, check the function's name and its
argument types against the GTK documentation. All windows are gone afterwards;
`start-gtk-server` starts a new GTK-server.

### … has no GTK object anymore: it was destroyed.

The widget was destroyed, or its window was closed, and the Lisp object was
used afterwards. A closed window destroys all its widgets. Handlers and loop
tasks that refer to widgets of another window should check that it is still
open, for example with `(member window (open-windows))`.

### … has no … event, so :ON-… cannot be given.

The widget does not have that event: a label has no `:on-click`, for example.
The widget reference lists the events of each class. Every widget has the
pointer and key events (`:on-press`, `:on-key` and so on).

### … cannot be the :NAME of a part of …: it is a Common Lisp symbol.

The `:name` of a widget in `define-window` becomes a reader function, so it
cannot be a symbol of the `common-lisp` package, such as `search`, `list` or
`position`. Choose another name.

### The property … can only be given when … is created

Some GTK properties are fixed when the object is created; they are given as
initargs and cannot be set later. The widget reference marks them as "initarg
only".

### ;; Error in the clicked handler of …

A handler signalled an error. The error is printed, and the program goes on
with the next event. To get the debugger instead, which shows where the error
happened:

```{.lisp .norun}
(setf *handler-errors* :debug)
```

A handler given as a symbol that has no function definition gives "The
function … is undefined" this way: the symbol is misspelled, or in another
package, or its `define-handler` was not evaluated yet.

## Windows and events

### A window does not appear

- The window was created but not shown. `open-window` shows it;
  `make-instance` alone does not, until `(setf (visible window) t)`.
- The event loop is not running, so GTK never draws. `start-gtk-server` starts
  it, except with `:event-loop nil`; then `process-events` or `run` must be
  called.
- On macOS, the window may open behind other windows, or on another desktop
  (Space) than the one shown.

### Clicks and other events do nothing

- The event loop is not running (see above).
- The handler runs, but fails; its error is printed on `*error-output*`, which
  in some editors goes to a separate buffer.
- The handler is a method of another class: `define-handler` names the window
  class it applies to.

### The window stops reacting for a while

A handler takes long. While it runs, no other events are handled, and the
window is not redrawn. Long work belongs in a thread of its own; see "Long
computations" in the cookbook.

### A changed layout does not show

`define-window` creates the widgets when a window is opened. After the layout
is changed and `define-window` evaluated again, windows opened afterwards have
the new layout; open ones keep their widgets. Close the window and open a new
one. Handlers and other methods, by contrast, apply to open windows at once.

### Text decorations do not change

GTK 4.22 does not redraw a label's line-through or underline when its CSS
classes or the style sheets change. `add-css-class`, `remove-css-class` and
`load-css` work around that. Classes changed through `gtk-call` do not; use the
toolkit's functions.

## macOS

### Large windows are black or distorted

On a display set to a scaled resolution in System Settings, for example a 4K
display that "looks like" 3008 × 1692, GTK 4 draws large windows black, or with
text far too large. Smaller windows are not affected. It is a GTK bug, which
GTK's own demonstration programs show as well. The display's default
resolution avoids it.

### The green button does not make the window full screen

GTK 4 on macOS cannot take a window out of full screen again: the title bar does
not come back. The toolkit therefore turns full screen off, and the green
button zooms the window instead. `(start-gtk-server :full-screen t)` allows
full screen anyway.

### The appearance differs from the pictures in this manual

The pictures show the macOS look, which is the default on macOS: the system
font, macOS's colours, and light or dark like the system. Elsewhere, and with
`(start-gtk-server :look :gtk)`, GTK's own theme, Adwaita, is used.

### This GTK-server does not know the command gtk_server_macos_appearance

The GTK-server is older than this toolkit's macOS look, which asks it to
follow the system's light or dark appearance. Windows still work, but stay
light. Build and install a current
[gtk-server-jetmonk](https://github.com/jetmonk/gtk-server-jetmonk) (October 26,
2026, commit fc69f25, or later); the version number, 2.4.7, does not tell
them apart. The warning is a `gtk-server-feature-missing`, which
`muffle-warning` silences.

### The canvas: cffi cannot load the Cairo library

cffi does not search MacPorts' and Homebrew's library directories by default.
Before the canvas system is loaded, for example in the Lisp's init file:

```{.lisp .norun}
(push #p"/opt/local/lib/" cffi:*foreign-library-directories*)    ; MacPorts
(push #p"/opt/homebrew/lib/" cffi:*foreign-library-directories*) ; Homebrew
```

## Looking closer

`*debug*` prints every command sent to GTK-server and every reply:

```{.lisp .norun}
(setf *debug* t)
```

`start-gtk-server` with `:log-file` makes GTK-server write every command it
receives to a file. Both show exactly what the toolkit asked GTK to do, which
is usually enough to find out why something happened.
