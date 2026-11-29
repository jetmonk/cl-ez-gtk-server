;;;; Tests for list-view.

(in-package #:cl-ez-gtk-server/tests)

(defun shown-labels (widget)
  "The texts of the GtkLabels inside WIDGET, as GTK drew them."
  (let ((texts '()))
    (labels ((walk (handle)
               (loop for child = (ezgtk::gtk-call "gtk_widget_get_first_child" :pointer '(:pointer) handle)
                       then (ezgtk::gtk-call "gtk_widget_get_next_sibling" :pointer '(:pointer) child)
                     while child
                     do (when (equal (ezgtk::gtk-call "g_type_name_from_instance" :string '(:pointer) child) "GtkLabel")
                          (push (ezgtk::gtk-call "gtk_label_get_label" :string '(:pointer) child) texts))
                        (walk child))))
      (walk (ezgtk::gtk-object-handle widget)))
    (nreverse texts)))

(define-window fruit-window ()
  ((chosen :initform '() :accessor chosen))
  (:default-size 200 300)
  (:layout
    (column
      (scrolled :expand t
        (list-view :name fruit :items '("Apple" "Banana" "Cherry")
                   :on-change 'fruit-changed :on-activate 'fruit-activated)))))

(define-handler fruit-changed ((w fruit-window) list)
  (push (list :changed (selected-text list)) (chosen w)))

(define-handler fruit-activated ((w fruit-window) list &key position)
  (push (list :activated position) (chosen w)))

(deftest list-view-items
  (with-gtk-server (:event-loop nil)
    (let* ((w (open-window 'fruit-window))
           (l (fruit w)))
      (check (equal (items l) '("Apple" "Banana" "Cherry")) ":items")
      (check (= (selected l) -1) "nothing selected at first")
      (check (null (selected-text l)) "so no selected-text")
      (process-events)
      (check (equal (shown-labels l) '("Apple" "Banana" "Cherry")) "GTK makes the rows from the template")
      (setf (selected l) 1)
      (check (equal (selected-text l) "Banana") "(setf selected)")
      (setf (selected-text l) "Cherry")
      (check (= (selected l) 2) "(setf selected-text)")
      (setf (items l) '("Kiwi" "Lime"))
      (process-events)
      (check (equal (shown-labels l) '("Kiwi" "Lime")) "new items are shown")
      (check (= (selected l) -1) "new items: nothing selected")
      (setf (items l) (loop for i below 2000 collect (format nil "Item ~d" i)))
      (check (= (length (items l)) 2000) "2000 items")
      (process-events)
      (let ((shown (length (shown-labels l))))
        ;; GTK makes the rows around the visible ones, a few hundred at most
        (check (< 0 shown 500) (format nil "only rows near the visible ones are made (~d of 2000)" shown))))
    (check (null (glib-warnings)) "no GLib warnings")))

(deftest list-view-events
  (with-gtk-server (:event-loop nil)
    (let* ((w (open-window 'fruit-window))
           (l (fruit w)))
      (process-events)
      (setf (chosen w) '())
      (setf (selected l) 1)
      (process-events)
      (check (equal (chosen w) '((:changed "Banana"))) ":on-change when the selection changes")
      (ezgtk::call-gtk-function (ezgtk::cached-gtk-function "g_signal_emit_by_name" :void '(:widget :string :int) 2)
                                (list l "activate" 2))
      (process-events)
      (check (equal (first (chosen w)) '(:activated 2)) ":on-activate with the row's position"))
    (check (null (glib-warnings)) "no GLib warnings")))

(deftest list-view-speed
  (with-gtk-server (:event-loop nil)
    (let ((l (make-instance 'list-view))
          (items (loop for i below 10000 collect (format nil "Item ~d" i)))
          (start (get-internal-real-time)))
      (setf (items l) items)
      (format t "~&  10000 items set in ~,1f ms~%"
              (/ (- (get-internal-real-time) start) (/ internal-time-units-per-second 1000)))
      (check (= (length (items l)) 10000) "10000 items"))))

;;; List boxes

(define-window task-window ()
  ((log :initform '() :accessor task-log))
  (:default-size 300 300)
  (:layout
    (scrolled :expand t
      (list-box :name tasks :on-change 'task-selected :on-activate 'task-activated
        (row :name first-task (check :name first-check :on-toggle 'task-toggled) "Water the plants")
        (row (check :on-toggle 'task-toggled) "Write the report")))))

(define-handler task-selected ((w task-window) list)
  (push (list :selected (selected list)) (task-log w)))

(define-handler task-activated ((w task-window) list &key position child)
  (push (list :activated position child) (task-log w)))

(define-handler task-toggled ((w task-window) check)
  (push (list :toggled (active check)) (task-log w)))

(deftest list-box-rows
  (with-gtk-server (:event-loop nil)
    (let* ((w (open-window 'task-window))
           (l (tasks w)))
      (process-events)
      (check (= (length (children l)) 2) "rows from the layout")
      (check (eq (container (first-task w)) l) "a row's container is the list-box")
      (check (equal (shown-labels l) '("Water the plants" "Write the report")) "rows of several widgets")
      ;; The window gives the first row the focus, which selects it
      (check (= (selected l) 0) "the focused row is selected")
      (setf (selected l) nil)
      (check (= (selected l) -1) "(setf selected) nil")
      (let ((new (make-instance 'label :label "Call the bank")))
        (add-child l new :position 1)
        (check (eq (second (children l)) new) ":position inserts")
        (process-events)
        (check (equal (shown-labels l) '("Water the plants" "Call the bank" "Write the report"))
               "GTK agrees about the order")
        (setf (selected l) 1)
        (check (eq (selected-child l) new) "(setf selected), selected-child")
        (setf (selected-child l) (first-task w))
        (check (= (selected l) 0) "(setf selected-child)")
        (check (equal (selected-children l) (list (first-task w))) "selected-children")
        (setf (selected l) nil)
        (check (null (selected-child l)) "nothing selected")
        (remove-child l new)
        (check (equal (shown-labels l) '("Water the plants" "Write the report")) "remove-child")
        (check (equal (label new) "Call the bank") "a removed row stays usable")
        (add-child l new)
        (check (eq (third (children l)) new) "and can be added again, at the end")
        (destroy new)
        (check (= (length (children l)) 2) "destroying a row")
        (process-events)
        (check (equal (shown-labels l) '("Water the plants" "Write the report")) "removes it"))
      (setf (selection-mode l) :multiple)
      (with-batch ()
        (dotimes (i 100)
          (add-child l (make-instance 'label :label (format nil "Row ~d" i)))))
      (check (= (length (children l)) 102) "100 rows in a batch")
      (gtk-call-select-row l 5)
      (gtk-call-select-row l 7)
      (check (equal (mapcar #'label (selected-children l)) '("Row 3" "Row 5"))
             "several selected with :multiple"))
    (check (null (glib-warnings)) "no GLib warnings")))

(defun gtk-call-select-row (list-box i)
  (ezgtk::gtk-call "gtk_list_box_select_row" :void '(:widget :pointer) list-box
                   (ezgtk::%list-box-row-at-index list-box i)))

(deftest list-box-events
  (with-gtk-server (:event-loop nil)
    (let* ((w (open-window 'task-window))
           (l (tasks w)))
      (process-events)
      (setf (task-log w) '())
      (setf (selected l) 1)
      (process-events)
      (check (equal (task-log w) '((:selected 1))) ":on-change when the selection changes")
      (setf (task-log w) '())
      (ezgtk::call-gtk-function (ezgtk::cached-gtk-function "g_signal_emit_by_name" :void '(:widget :string :pointer) 2)
                                (list l "row-activated" (ezgtk::%list-box-row-at-index l 0)))
      (process-events)
      (check (equal (task-log w) (list (list :activated 0 (first-task w))))
             ":on-activate with the position and the row's widget")
      (setf (task-log w) '())
      (setf (active (first-check w)) t)
      (process-events)
      (check (equal (task-log w) '((:toggled t))) "widgets in rows have their own events"))
    (check (null (glib-warnings)) "no GLib warnings")))
