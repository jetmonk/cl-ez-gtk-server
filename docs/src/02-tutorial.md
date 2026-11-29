# Tutorial: a to-do list

This chapter develops a small program: a list of tasks that can be added,
ticked off, removed, saved and loaded, with a menu and keyboard shortcuts. Each
step adds to the previous ones and can be evaluated at the REPL with the window
open. The code assumes a package that uses `ezgtk`, as in the previous chapter,
and a running GTK-server.

## The window

The window has an entry and a button for new tasks, a list for the tasks, and
a status line. `list-box` is a list whose rows are ordinary widgets; inside a
`scrolled` window it scrolls when the rows do not fit.

```{.lisp image="tutorial-window.png"}
(define-window todo-window ()
  ((tasks :initform '() :accessor tasks))
  (:title "To do")
  (:default-size 360 380)
  (:layout
    (column
      (row (entry :name new-task :hexpand t :placeholder-text "New task"
                  :on-activate 'add-task)
           (button :label "Add" :on-click 'add-task))
      (scrolled :expand t
        (list-box :name task-list))
      (label :name status :halign :start :css-class "dim-label"))))

(defvar *todo* (open-window 'todo-window))
*todo*
```

![The empty window](../images/tutorial-window.png)

The slot `tasks` holds the program's data. The handler `add-task` is named
here and defined later; until then, Enter and the button do nothing.

## The tasks

A task has a text and a flag. Each task is shown as a row: a check button, the
text, and a button to remove it.

```lisp
(defstruct task text done)

(defun task-row (task)
  "A row for TASK: a check button, its text, and a button that removes it."
  (let ((row (make-instance 'row :margin 4))
        (text (make-instance 'label :label (task-text task) :hexpand t :xalign 0)))
    (add-child row (make-instance 'check
                                  :active (task-done task)
                                  :on-toggle (lambda (window check &key)
                                               (finish-task window task text
                                                            (active check)))))
    (add-child row text)
    (add-child row (make-instance 'button
                                  :label "×" :css-class "flat"
                                  :on-click (lambda (window button &key)
                                              (declare (ignore button))
                                              (remove-task window task row))))
    (when (task-done task)
      (add-css-class text "done"))
    row))
```

The handlers are closures: each knows its task and its row. The functions they
call, `finish-task` and `remove-task`, follow in a later section.

`show-tasks` replaces all rows by rows for the window's tasks, and
`update-status` counts them:

```lisp
(defun show-tasks (window)
  "Replace the rows of WINDOW's list by rows for its tasks."
  (with-batch ()
    (dolist (row (children (task-list window)))
      (destroy row))
    (dolist (task (tasks window))
      (add-child (task-list window) (task-row task))))
  (update-status window))

(defun update-status (window)
  (let ((tasks (tasks window)))
    (setf (label (status window))
          (format nil "~d task~:p, ~d done"
                  (length tasks) (count-if #'task-done tasks)))))
```

`with-batch` sends the GTK calls of its body together instead of one at a time,
which makes building many widgets several times faster. It changes nothing
else.

Some tasks to show:

```{.lisp image="tutorial-tasks.png"}
(setf (tasks *todo*)
      (list (make-task :text "Water the plants")
            (make-task :text "Write the report" :done t)
            (make-task :text "Call the bank")))
(show-tasks *todo*)
*todo*
```

![Three tasks](../images/tutorial-tasks.png)

## Adding tasks

`add-task` is the handler for the button and for Enter in the entry. It adds
one row instead of rebuilding the list:

```lisp
(define-handler add-task ((w todo-window))
  (let ((text (string-trim " " (text (new-task w)))))
    (unless (string= text "")
      (let ((task (make-task :text text)))
        (setf (tasks w) (append (tasks w) (list task)))
        (add-child (task-list w) (task-row task))
        (setf (text (new-task w)) "")
        (update-status w)))))
```

Typing into the entry and pressing Enter now adds a task. The same from the
REPL:

```{.lisp image="tutorial-added.png"}
(setf (text (new-task *todo*)) "Buy bread")
(add-task *todo* nil)
*todo*
```

![A fourth task](../images/tutorial-added.png)

## Finishing and removing tasks

A finished task is shown struck through, by a CSS class. `load-css` adds a
style sheet for all windows; `add-css-class` and `remove-css-class` change the
classes of one widget.

```lisp
(load-css ".done { text-decoration: line-through; opacity: 0.55; }")

(defun finish-task (window task text done)
  (setf (task-done task) done)
  (if done
      (add-css-class text "done")
      (remove-css-class text "done"))
  (update-status window))

(defun remove-task (window task row)
  (setf (tasks window) (remove task (tasks window)))
  (destroy row)
  (update-status window))
```

The check buttons and the × buttons work from now on, in the rows already shown
too, since the closures call these functions by name. A style sheet applies to
widgets created before it was loaded as well, so "Write the report" is now
struck through. Ticking the first task from the REPL:

```{.lisp image="tutorial-done.png"}
(let* ((first-row (first (children (task-list *todo*))))
       (check (first (children first-row))))
  (setf (active check) t))
*todo*
```

![The first task finished](../images/tutorial-done.png)

Setting `active` from Lisp runs the `:on-toggle` handler, as a click does.

## Saving and loading

The tasks are saved as a text file, one task per line, with `x` in front of
finished ones. The file format is plain Lisp, without GTK:

```lisp
(defun write-tasks (tasks file)
  (with-open-file (s file :direction :output :if-exists :supersede)
    (dolist (task tasks)
      (format s "~:[ ~;x~] ~a~%" (task-done task) (task-text task)))))

(defun read-tasks (file)
  (with-open-file (s file)
    (loop for line = (read-line s nil)
          while line
          when (> (length line) 2)
            collect (make-task :text (subseq line 2)
                               :done (char= (char line 0) #\x)))))

(defvar *file* (merge-pathnames "tasks.txt" (uiop:temporary-directory)))
(write-tasks (tasks *todo*) *file*)
(length (read-tasks *file*))
```

The handlers ask for a file name with `choose-file`, which shows the system's
file dialog and returns a pathname, or `nil` when the dialog is cancelled:

```lisp
(define-handler open-tasks ((w todo-window))
  (let ((file (choose-file :title "Open a task list"
                           :filters '(("Task lists" "*.txt") ("All files" "*")))))
    (when file
      (setf (tasks w) (read-tasks file))
      (show-tasks w))))

(define-handler save-tasks ((w todo-window))
  (let ((file (choose-file :mode :save :title "Save the task list" :name "tasks.txt")))
    (when file
      (write-tasks (tasks w) file))))
```

`choose-file` waits for the answer; events are processed meanwhile, so other
windows keep working.

## A menu and keyboard shortcuts

Open and Save belong in a menu. A `menu-bar` takes a list of menus; each item
names a handler, and may have a keyboard shortcut. `<Primary>` is the Command
key on macOS and Control elsewhere.

The window class is defined again, with a menu bar above the previous layout.
Two more handlers complete the menu:

```lisp
(define-window todo-window ()
  ((tasks :initform '() :accessor tasks))
  (:title "To do")
  (:default-size 360 420)
  (:layout
    (column :margin 0 :spacing 0
      (menu-bar :menu '(("File" ("Open…" open-tasks :shortcut "<Primary>o")
                                ("Save as…" save-tasks :shortcut "<Primary>s")
                                :separator
                                ("Close" close-tasks :shortcut "<Primary>w"))
                        ("Edit" ("Remove finished tasks" remove-finished))))
      (column :margin 12 :expand t
        (row (entry :name new-task :hexpand t :placeholder-text "New task"
                    :on-activate 'add-task)
             (button :label "Add" :on-click 'add-task))
        (scrolled :expand t
          (list-box :name task-list))
        (label :name status :halign :start :css-class "dim-label")))))

(define-handler remove-finished ((w todo-window))
  (setf (tasks w) (remove-if #'task-done (tasks w)))
  (show-tasks w))

(define-handler close-tasks ((w todo-window))
  (destroy w))
```

A changed layout applies to windows opened afterwards; a window that is
already open keeps its widgets. The old window is closed and a new one opened,
with the tasks from the file:

```{.lisp image="tutorial-menu.png"}
(destroy *todo*)
(setf *todo* (open-window 'todo-window))
(setf (tasks *todo*) (read-tasks *file*))
(show-tasks *todo*)
*todo*
```

![The window with a menu bar](../images/tutorial-menu.png)

The handlers defined earlier, `add-task` and the others, apply to the new
window unchanged, since they are methods of the class.

## Running it as a program

So far the program ran in the REPL. As a program of its own, it starts
GTK-server without the background thread, opens the window, and processes
events with `run` until the last window is closed:

```{.lisp .norun}
(defun main ()
  (start-gtk-server :event-loop nil)
  (open-window 'todo-window)
  (run)
  (stop-gtk-server))
```

With the code in a file `todo.lisp`, in a package `todo`:

```sh
sbcl --non-interactive --eval '(ql:quickload "cl-ez-gtk-server")' \
     --load todo.lisp --eval '(todo:main)'
```

## Summary

- `define-window` describes a window: its slots, and a layout of named widgets.
- Handlers are methods (`define-handler`) or closures, and can be redefined
  while the program runs.
- Program data stays in Lisp, here a list of structures; the widgets show it.
- `with-batch` speeds up building many widgets.
- CSS classes, `load-css` and `add-css-class` change the appearance.
- `choose-file` and the other dialogs return their answer like functions.
- `menu-bar` items name handlers and carry keyboard shortcuts.

The complete program is in `examples/todo-demo.lisp`, in a shorter form.
