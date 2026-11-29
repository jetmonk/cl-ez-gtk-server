;;;; A to-do list: a list-box whose rows hold a check button, a label and a button.
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server")
;;;;   (load "examples/todo-demo.lisp")
;;;;   (ezgtk-todo:todo)      ; type a task and press Enter; tick it, or delete it with ×

(defpackage #:ezgtk-todo
  (:use #:cl #:ezgtk)
  (:export #:todo))

(in-package #:ezgtk-todo)

(define-window todo-window ()
  ()
  (:title "To do")
  (:default-size 360 400)
  (:layout
    (column :margin 12
      (row (entry :name new-task :hexpand t :placeholder-text "A new task" :on-activate 'add-task)
           (button :label "Add" :on-click 'add-task))
      (scrolled :expand t
        (list-box :name tasks :on-change 'task-selected :on-activate 'task-activated))
      (label :name status :halign :start :css-class "dim-label"))))

(defun task-row (text)
  "A row for a task: a check button, the text and a delete button."
  (let ((row (make-instance 'row :margin 4)))
    (add-child row (make-instance 'check :on-toggle 'task-ticked))
    (add-child row (make-instance 'label :label text :halign :start :hexpand t))
    (add-child row (make-instance 'button :label "×" :css-class "flat" :on-click 'task-deleted))
    row))

(defun task-text (row) (label (second (children row))))

(defun show-status (w)
  (let ((rows (children (tasks w))))
    (setf (label (status w))
          (format nil "~d task~:p, ~d done" (length rows)
                  (count-if (lambda (row) (active (first (children row)))) rows)))))

(defmethod initialize-instance :after ((w todo-window) &key (initial-tasks '()))
  (with-batch ()
    (dolist (text initial-tasks) (add-child (tasks w) (task-row text))))
  (show-status w))

(define-handler add-task ((w todo-window))
  (let ((text (string-trim " " (text (new-task w)))))
    (when (plusp (length text))
      (add-child (tasks w) (task-row text))
      (setf (text (new-task w)) "")
      (show-status w))))

(define-handler task-ticked ((w todo-window) check)
  ;; The check's container is the row: grey out its text when done
  (setf (sensitive (second (children (container check)))) (not (active check)))
  (show-status w))

(define-handler task-deleted ((w todo-window) button)
  (destroy (container button))
  (show-status w))

(define-handler task-selected ((w todo-window) list)
  (let ((row (selected-child list)))
    (when row (setf (label (status w)) (format nil "Selected: ~a" (task-text row))))))

(define-handler task-activated ((w todo-window) list &key position child)
  (setf (label (status w)) (format nil "Activated row ~d: ~a" position (task-text child))))

(defun todo ()
  "Open a to-do list."
  (unless (and *connection* (connection-alive-p *connection*))
    (start-gtk-server))
  (open-window 'todo-window :initial-tasks '("Water the plants" "Write the report" "Call the bank")))
