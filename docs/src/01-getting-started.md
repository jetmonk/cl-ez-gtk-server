# Getting started

cl-ez-gtk-server is a Common Lisp toolkit for desktop user interfaces. GTK 4
draws the windows; a separate program, GTK-server, runs GTK and is driven by
Lisp over a pipe. Widgets are CLOS objects, events call Lisp functions, and a
running program can be changed from the REPL.

This chapter covers installation, a first window, and the way windows and
handlers can be modified while they are open.

## Requirements

- GTK-server, in the gtk-server-jetmonk version, built for GTK 4
  (`gtk-server-gtk4`).
- A Common Lisp implementation with ASDF and Quicklisp. The toolkit is tested
  with SBCL on macOS.
- The library bordeaux-threads, available from Quicklisp.

## Installing GTK-server

On macOS with MacPorts:

```sh
sudo port install gtk4 libffi
git clone https://github.com/jetmonk/gtk-server-jetmonk.git
cd gtk-server-jetmonk/src
./configure CPPFLAGS="-I/opt/local/include" LDFLAGS="-L/opt/local/lib"
make
sudo make install
```

With Homebrew, the prefix is `/opt/homebrew` instead of `/opt/local`. On Linux,
the GTK 4 and libffi development packages of the distribution are needed;
`./configure`, `make` and `sudo make install` then build and install it.

The program should then be on the `PATH`:

```sh
gtk-server-gtk4 -v
```

If it is installed elsewhere, set `ezgtk:*gtk-server-program*` to its full
path.

## Loading the toolkit

The system is `cl-ez-gtk-server`. With the source directory in
`~/quicklisp/local-projects/`, or anywhere else ASDF looks:

```{.lisp .norun}
(ql:quickload "cl-ez-gtk-server")
```

The package is `cl-ez-gtk-server`, with the nickname `ezgtk`. The examples in
this manual are written in a package that uses it:

```lisp
(defpackage #:hello
  (:use #:cl #:ezgtk))

(in-package #:hello)
```

## A first window

`start-gtk-server` starts GTK-server and a background thread that processes
its events, so the REPL remains available:

```{.lisp .norun}
(start-gtk-server)
```

`open-window` creates a window and shows it. `make-instance` creates any
widget, and `add-child` puts a widget into a container:

```{.lisp image="first-window.png"}
(defvar *window*
  (open-window 'window :title "Hello" :default-width 300 :default-height 120))

(add-child *window* (make-instance 'label :label "Hello from Lisp"))
*window*
```

![A window with a label](../images/first-window.png)

## Modifying a running window

Every GTK property of a widget is an accessor, which can be read and set at
any time. The window's title, for example:

```lisp
(setf (title *window*) "Hello again")
```

A window holds a single child. To show several widgets, the child is a
container, such as a box, which arranges its children in a row or a column.
Adding the box replaces the label:

```{.lisp image="button.png"}
(defvar *box* (make-instance 'box :orientation :vertical :spacing 8 :margin 12))
(defvar *greeting* (make-instance 'label :label "Not clicked yet"))

(add-child *window* *box*)
(add-child *box* *greeting*)
(add-child *box* (make-instance 'button
                                :label "Click"
                                :on-click (lambda (window button &key)
                                            (declare (ignore window button))
                                            (setf (label *greeting*) "Clicked"))))
*window*
```

![A label and a button](../images/button.png)

The value of `:on-click` is called with the window and the button when the
button is clicked. Each kind of event has such an initarg; `:on-change`,
`:on-activate` and `:on-toggle` are others.

## Window classes

For a program, a window is better described once, as a class, with
`define-window`. Each window opened from the class has its own widgets and its
own slots.

```lisp
(define-window greeter ()
  ((count :initform 0 :accessor greet-count))
  (:title "Greeter")
  (:default-size 360 140)
  (:layout
    (column
      (row "Name:" (entry :name name :hexpand t :on-activate 'greet))
      (button :label "Greet" :on-click 'greet)
      (label :name result))))

(define-handler greet ((w greeter))
  (incf (greet-count w))
  (setf (label (result w))
        (format nil "Hello, ~a (greeting ~d)"
                (text (name w)) (greet-count w))))

(defvar *greeter* (open-window 'greeter))
```

- `:layout` is a tree of widgets. `column` and `row` are boxes, a string is a
  label, and `:name` names a widget.
- Each named widget gets a reader of the same name: `(name w)` is the entry,
  `(result w)` the label.
- The slots, here `count`, hold the window's state.
- `define-handler` defines a handler as a method on the window class. The
  symbol `greet` is given both for the button and for Enter in the entry.

The window can also be operated from the REPL, which is useful for testing:

```{.lisp image="greeter.png"}
(setf (text (name *greeter*)) "Ada")
(greet *greeter* nil)
*greeter*
```

![The greeter after a greeting](../images/greeter.png)

## Redefining handlers

Handlers are looked up when an event occurs, so a redefinition takes effect
in windows that are already open:

```lisp
(define-handler greet ((w greeter))
  (incf (greet-count w))
  (setf (label (result w))
        (format nil "Greetings, ~a" (string-upcase (text (name w))))))
```

The next click on "Greet" calls the new definition. The same holds for
methods, functions called by handlers, and CSS style sheets loaded with
`load-css`.

## Stopping

Windows close with their close button, or with `destroy`. `stop-gtk-server`
closes all windows and stops GTK-server:

```{.lisp .norun}
(stop-gtk-server)
```

GTK-server also stops when Lisp exits.

## Further reading

- The tutorial develops a small program step by step.
- The cookbook collects solutions to common tasks: files, tables, drawing,
  menus, dark mode.
- The reference describes every widget, with its properties and events.
