;;;; Tests for define-window, the layout language and open-window.

(in-package #:cl-ez-gtk-server/tests)

;; The greeter from DESIGN.md
(define-window greeter ()
  ((greetings :initform 0 :accessor greetings))
  (:title "Greeter")
  (:default-size 360 140)
  (:layout
    (column
      (row "Name:" (entry :name name :expand t :on-activate 'greet))
      (button :name greet-button :label "Greet" :on-click 'greet)
      (label :name result))))

(define-handler greet ((w greeter))
  (incf (greetings w))
  (setf (label (result w)) (format nil "Hello, ~a! (#~a)" (text (name w)) (greetings w))))

;; A subclass without a layout of its own inherits the greeter's
(define-window polite-greeter (greeter)
  ((politeness :initform :high :reader politeness))
  (:title "Polite greeter"))

;; A grid with positions, and a widget class of the application's own (from object-tests)
(define-window grid-window ()
  ()
  (:layout
    (grid :name the-grid
      (label :name a :label "a")
      (label :name b :label "b" :column 1 :row 0)
      (button :name c :label "c" :column 0 :row 1 :width 2)
      (counted-label :name d :label "d" :column 2 :row 2))))

(deftest greeter-window
  (with-gtk-server (:event-loop nil)
    (let ((w (open-window 'greeter)))
      (check (typep w 'window) "open-window returns the window")
      (check (equal (title w) "Greeter") "window option :title")
      (check (= (default-width w) 360) "window option :default-size")
      (check (visible w) "open-window shows it")
      (check (typep (name w) 'entry) "named part: a slot with a reader")
      (check (eq (part-name (name w)) 'name) "the part knows its name")
      (check (search "NAME" (prin1-to-string (name w)) :test #'char-equal) "print-object shows the name")
      (let ((root (child w)))
        (check (typep root 'column) "the outermost form is the window's child")
        (check (= (margin-top root) 12) "the outermost container gets a margin of 12")
        (check (eq (orientation root) :vertical) "column is vertical")
        (check (= (spacing root) 6) "with spacing 6")
        (let ((row (first (children root))))
          (check (eq (orientation row) :horizontal) "row is horizontal")
          (check (typep (first (children row)) 'label) "a string is a label")
          (check (equal (label (first (children row))) "Name:") "with the string as text")
          (check (and (hexpand (name w)) (vexpand (name w))) ":expand t expands both ways")))
      (setf (text (name w)) "Lisp")
      (emit (greet-button w) "clicked")
      (process-events)
      (check (equal (label (result w)) "Hello, Lisp! (#1)") "the handler named in the layout ran")
      (emit (name w) "activate")
      (process-events)
      (check (equal (label (result w)) "Hello, Lisp! (#2)") "the same handler for Enter in the entry")
      (check (= (greetings w) 2) "the window's own slot keeps the state"))))

(deftest independent-windows
  (with-gtk-server (:event-loop nil)
    (let ((one (open-window 'greeter :title "One"))
          (two (open-window 'greeter :title "Two")))
      (check (equal (title one) "One") "an initarg overrides the window option")
      (check (not (eq (result one) (result two))) "each window has its own parts")
      (emit (greet-button one) "clicked")
      (process-events)
      (check (and (= (greetings one) 1) (= (greetings two) 0)) "and its own state")
      (ezgtk::gtk-call "gtk_window_close" :void '(:widget) one)
      (process-events)
      (check (null (ezgtk::gtk-object-handle one)) "closing one forgets it")
      (check (ezgtk::gtk-object-handle (result two)) "the other stays"))))

(deftest window-inheritance
  (with-gtk-server (:event-loop nil)
    (let ((w (open-window 'polite-greeter)))
      (check (equal (title w) "Polite greeter") "the subclass's option")
      (check (eq (politeness w) :high) "the subclass's slot")
      (check (typep (result w) 'label) "the inherited layout and parts")
      (setf (text (name w)) "you")
      (emit (greet-button w) "clicked")
      (process-events)
      (check (equal (label (result w)) "Hello, you! (#1)") "the inherited handler"))))

(deftest grid-layout
  (with-gtk-server (:event-loop nil)
    (let* ((w (open-window 'grid-window))
           (g (the-grid w)))
      (flet ((at (column row)
               (find-object (ezgtk::gtk-call "gtk_grid_get_child_at" :widget '(:widget :int :int) g column row))))
        (check (eq (at 0 0) (a w)) "default position: column 0, next row")
        (check (eq (at 1 0) (b w)) ":column 1 :row 0")
        (check (and (eq (at 0 1) (c w)) (eq (at 1 1) (c w))) ":width 2 spans two columns")
        (check (eq (at 2 2) (d w)) "an application's own widget class in a layout")
        (check (typep (d w) 'counted-label) "with its own class")))))

(deftest toolkit-initargs
  (with-gtk-server (:event-loop nil)
    (let ((l (make-instance 'label :margin 5 :css-class '("big" "red") :expand t)))
      (check (every (lambda (f) (= (funcall f l) 5)) (list #'margin-top #'margin-bottom #'margin-start #'margin-end))
             ":margin sets all four margins")
      (check (and (hexpand l) (vexpand l)) ":expand")
      (check (every (lambda (c) (ezgtk::gtk-call "gtk_widget_has_css_class" :bool '(:widget :string) l c))
                    '("big" "red"))
             ":css-class adds the classes"))
    (check (signals-error-p (lambda () (make-instance 'row :margin 'not-a-number))) "a wrong :margin is an error")))
