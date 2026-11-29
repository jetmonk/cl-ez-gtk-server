# Cookbook

Short solutions to common tasks. Each section stands on its own; the code
assumes a package that uses `ezgtk` and a running GTK-server.

## Choosing a file

`choose-file` shows the system's file dialog and returns a pathname, or `nil`
when the dialog is cancelled. It waits for the answer; events are processed
meanwhile.

```{.lisp .norun}
(choose-file)                                   ; a file to open
(choose-file :mode :save :name "untitled.txt")  ; a file to save, with a suggested name
(choose-file :mode :folder)                     ; a directory
(choose-file :mode :open-multiple)              ; a list of files

(choose-file :title "Open an image"
             :folder (user-homedir-pathname)
             :filters '(("Images" "*.png" "*.jpg") ("All files" "*")))
```

The dialog is shown over the active window; `:parent` names another one.

## Asking a question

`ask-question` shows a message with buttons and returns the label of the
button chosen. `:cancel` is the label returned when the dialog is closed
without a choice, with Escape for example.

```{.lisp .norun}
(ask-question "Save the changes?"
              :detail "The document was changed since it was last saved."
              :buttons '("Cancel" "Discard" "Save")
              :cancel "Cancel")
;; => "Save", "Discard" or "Cancel"

(show-message "The file was saved.")
```

`choose-color` and `choose-font` work the same way and return a colour as
`(red green blue alpha)` and a font as a string like `"Serif 12"`.

## A long list of strings

A `list-view` shows any number of strings; GTK creates rows only for the
visible part. It belongs in a `scrolled` window.

```{.lisp image="cookbook-list.png"}
(defvar *fruit*
  (open-window 'window :title "Fruit" :default-width 220 :default-height 200))

(let ((scrolled (make-instance 'scrolled :margin 8))
      (list (make-instance 'list-view
                           :items '("Apple" "Apricot" "Banana" "Cherry" "Date"
                                    "Fig" "Grape" "Kiwi" "Lemon" "Mango")
                           :on-change (lambda (window list &key)
                                        (declare (ignore window))
                                        (format t "~&Chose ~a~%" (selected-text list))))))
  (add-child *fruit* scrolled)
  (add-child scrolled list)
  (setf (selected list) 2))
*fruit*
```

![A list view](../images/cookbook-list.png)

`(setf (items list) ...)` replaces the strings; ten thousand take about 30 ms.
`:on-activate` reports a double click or Enter, with the row's `:position`.

## A table

A `column-view` shows rows of values in columns. The user sorts it by clicking
a column's title. Columns have a kind: `:text`, `:number`, `:check`,
`:progress` or `:icon`.

```{.lisp image="cookbook-table.png"}
(defvar *table*
  (make-instance 'column-view
                 :columns '(("Planet" :expand t) ("Moons" :kind :number)
                            ("Rings" :kind :check))
                 :rows '(("Mercury" 0 nil) ("Venus" 0 nil) ("Earth" 1 nil)
                         ("Mars" 2 nil) ("Jupiter" 95 t) ("Saturn" 146 t))))

(defvar *planets*
  (open-window 'window :title "Planets" :default-width 300 :default-height 260))
(add-child *planets* (let ((s (make-instance 'scrolled :margin 8)))
                       (add-child s *table*)
                       s))
(sort-by *table* 1 :descending)
*planets*
```

![A table, sorted by the number of moons](../images/cookbook-table.png)

Rows are always identified by their index in `rows`, however they are sorted:
`selected` is that index, `selected-row` the row itself. A row may hold more
values than there are columns; the others are kept for the program and not
shown, which is a convenient place for the object a row stands for.

## Drawing

A `canvas` shows pixels that Lisp draws with Cairo. It is in the system
`cl-ez-gtk-server/canvas`, which needs cffi and cl-cairo2.

```lisp
(asdf:load-system "cl-ez-gtk-server/canvas")
```

`with-canvas` makes `cairo:*context*` draw on the canvas and shows the result
afterwards:

```{.lisp image="cookbook-canvas.png"}
(defvar *canvas* (make-instance 'canvas :size '(300 180)))
(defvar *drawing* (open-window 'window :title "Drawing"))
(add-child *drawing* *canvas*)

(with-canvas (*canvas*)
  (clear-canvas *canvas* 1 1 1)
  (cairo:set-source-rgb 0.2 0.4 0.8)
  (cairo:rectangle 20 20 120 80)
  (cairo:fill-path)
  (cairo:set-source-rgb 0.9 0.4 0.1)
  (cairo:arc 200 110 50 0 (* 2 pi))
  (cairo:fill-path))
*drawing*
```

![A drawing](../images/cookbook-canvas.png)

The canvas reports the pointer with `:on-press`, `:on-motion` and
`:on-release`, with `:x` and `:y` in pixels; `examples/canvas-demo.lisp` is a
drawing program built that way.

## Animation

`animate` calls a function regularly, with the canvas and the seconds since the
start, and shows each frame. It returns an animation, which `stop-animation`
stops; returning `:stop` from the function stops it too.

```{.lisp image="cookbook-animation.png"}
(defvar *ball*
  (animate *canvas*
           (lambda (canvas seconds)
             (clear-canvas canvas 0.95 0.95 0.9)
             (cairo:set-source-rgb 0.85 0.3 0.1)
             (cairo:arc (+ 150 (* 100 (sin (* 2 seconds)))) 90 20 0 (* 2 pi))
             (cairo:fill-path))
           :fps 30))
(sleep 0.5)
*drawing*
```

![A frame of the animation](../images/cookbook-animation.png)

```lisp
(stop-animation *ball*)
```

The function runs in the event loop thread, between events, so it should take
well under one frame's time.

## Doing something regularly

`add-loop-task` makes the event loop call a function regularly. The function
returns the number of seconds until it wants to run again, or `nil` to stop.
A clock:

```{.lisp image="cookbook-clock.png"}
(defvar *clock* (open-window 'window :title "Clock" :default-width 200))
(defvar *time* (make-instance 'label :css-class "title-1" :margin 16))
(add-child *clock* *time*)

(defun show-time ()
  (when (member *clock* (open-windows))     ; stop when the window was closed
    (multiple-value-bind (s m h) (get-decoded-time)
      (setf (label *time*) (format nil "~2,'0d:~2,'0d:~2,'0d" h m s)))
    1))

(add-loop-task #'show-time)
(sleep 0.3)
*clock*
```

![A clock](../images/cookbook-clock.png)

An error in a loop task is printed, and the task is removed.

## Long computations

A handler runs in the event loop thread; while it runs, no other events are
handled and the window does not react. Long work therefore goes into a thread
of its own. Widgets can be changed from any thread:

```{.lisp image="cookbook-progress.png"}
(defvar *work*
  (open-window 'window :title "Working" :default-width 280 :default-height 70))
(defvar *bar* (make-instance 'progress :show-text t :margin 16))
(add-child *work* *bar*)

(defvar *worker*
  (bt:make-thread (lambda ()
                    (dotimes (i 10)
                      (sleep 0.05)                 ; the work
                      (setf (fraction *bar*) (/ (1+ i) 10))))
                  :name "worker"))
(bt:join-thread *worker*)
*work*
```

![Progress reported from another thread](../images/cookbook-progress.png)

Each call to GTK-server is atomic. Several calls that belong together, so that
no other thread's calls come between them, go into `with-gui`.

## A header bar

A header bar replaces the window's title bar and holds buttons. On macOS it
shows the system's window buttons.

```{.lisp image="cookbook-header-bar.png"}
(define-window viewer ()
  ()
  (:default-size 360 160)
  (:header-bar
    (header-bar
      (button :label "Open" :on-click 'open-something)
      (label :label "Viewer" :css-class "heading" :pack :title)
      (menu-button :icon-name "open-menu-symbolic" :pack :end
                   :menu '(("Preferences" show-preferences)
                           :separator
                           ("About" show-about)))))
  (:layout
    (label :label "The contents")))

(defvar *viewer* (open-window 'viewer))
*viewer*
```

![A window with a header bar](../images/cookbook-header-bar.png)

## Styling

Widgets are styled with CSS. `load-css` adds rules for all windows; a widget
takes CSS classes with `:css-class`, or later with `add-css-class`. Rules in
`@media (prefers-color-scheme: dark)` apply in dark mode.

```{.lisp image="cookbook-style.png"}
(load-css "
.note { padding: 8px 12px; border-radius: 8px;
        background-color: #fff4ce; color: #5c4400; }
@media (prefers-color-scheme: dark) {
  .note { background-color: #4a3b00; color: #ffe08a; }
}")

(defvar *styled* (open-window 'window :title "Styling" :default-width 300))
(add-child *styled*
           (make-instance 'label :label "A label with the class note."
                                 :css-class "note" :margin 16))
*styled*
```

![A styled label](../images/cookbook-style.png)

GTK's theme has classes of its own, among them `title-1` to `title-4`,
`heading`, `dim-label`, `monospace`, `suggested-action`, `destructive-action`,
`error`, `warning` and `success`. `*macos-css*` shows how the macOS look is
done.

## Keyboard shortcuts

Menu items take `:shortcut`. Shortcuts without a menu item are given to a
window as `:shortcuts`, or added with `add-shortcut`:

```lisp
(define-window editor ()
  ()
  (:shortcuts '(("<Primary>s" save-document)
                ("F5" reload-document)))
  (:layout (text-view :name text)))

(define-handler save-document ((w editor))
  (format t "~&Saving~%"))
```

`<Primary>` is the Command key on macOS and Control elsewhere. Other modifiers
are `<Shift>`, `<Control>`, `<Alt>` and `<Meta>`.

## Pointer and key events

Every widget has `:on-press`, `:on-release`, `:on-motion`, `:on-scroll` and
`:on-key`. The event data comes as keyword arguments:

```lisp
(define-window pad ()
  ()
  (:layout
    (label :name area :label "Click here" :expand t
           :on-press 'clicked-at)))

(define-handler clicked-at ((w pad) widget &key x y button modifiers)
  (setf (label (area w))
        (format nil "Button ~d at ~,0f, ~,0f~@[ with ~{~(~a~)~^+~}~]"
                button x y modifiers)))
```

`:on-key` gives `:key`, a character like `#\a` or a keyword like `:return`,
and `:modifiers`, a list like `(:shift :control)`. Keys go to the widget with
the keyboard focus.

## GTK functions without a toolkit function

Every GTK property is already an accessor. For other GTK functions,
`gtk-call` calls a C function by name, with the result type and the argument
types:

```lisp
(gtk-call "gtk_widget_get_width" :int '(:widget) *styled*)
```

`define-gtk-function` gives such a function a Lisp name:

```lisp
(define-gtk-function widget-width "gtk_widget_get_width" :int ((widget :widget)))
(widget-width *styled*)
```

`property` reads and sets any property by its GTK name, also of objects the
toolkit has no class for; the type is then needed:

```lisp
(property *styled* "title")
```

## Pictures of windows

`save-widget-image` saves a picture of a window or any widget as GTK draws it,
as a PNG file. The pictures in this manual are made that way.

```lisp
(save-widget-image *styled* (merge-pathnames "styled.png" (uiop:temporary-directory)))
```
