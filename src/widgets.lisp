;;;; What some widgets need beyond their GTK properties:
;;;;
;;;;   text-view    (text v): the whole text, through the view's GtkTextBuffer
;;;;   drop-down    (items d): the choices, as a list of strings; (selected-text d)
;;;;   scale, spin  (value w), (minimum w), (maximum w), (step-size w), through the
;;;;                widget's GtkAdjustment; the range is 0 to 100 in steps of 1 unless given
;;;;   picture      (filename p): the image file it shows
;;;;
;;;; Each is also an initarg: (drop-down :items '("Red" "Green") :selected 1).

(in-package #:cl-ez-gtk-server)

(defmacro declare-initargs (class &rest keys)
  "Declare KEYS valid initargs of CLASS. APPLY-TOOLKIT-INITARGS methods use them."
  ;; INITIALIZE-INSTANCE :BEFORE on CLASS is taken by DEFINE-GTK-CLASS, and :AFTER on a
  ;; window by DEFINE-WINDOW, so the declaration goes on SHARED-INITIALIZE
  `(defmethod shared-initialize :after ((object ,class) slot-names &key ,@keys)
     (declare (ignore slot-names ,@keys))))

(defun take-string (pointer)
  "The string at POINTER, a string the caller must free (\"transfer full\"): read it, then
free it with g_free. NIL for a NULL pointer."
  (when pointer
    ;; GTK-server reads a string only as a function's result. g_strstr_len with an empty
    ;; needle returns its haystack, so it turns the pointer into a STRING result.
    (prog1 (gtk-call "g_strstr_len" :string '(:pointer :long :string) pointer -1 "")
      (gtk-call "g_free" :void '(:pointer) pointer))))

;;; Text views

(declare-initargs text-view text)

(defun text-view-buffer (view)
  (gtk-call "gtk_text_view_get_buffer" :pointer '(:widget) view))

(defmethod text ((view text-view))
  (with-gui ((object-connection view))
    (let ((buffer (text-view-buffer view))
          ;; Two GtkTextIters, the start and the end of the text. One is 80 bytes in GTK4.
          (iters (gtk-call "g_malloc0" :pointer '(:long) 256)))
      (unwind-protect
           (progn
             (gtk-call "gtk_text_buffer_get_bounds" :void '(:pointer :pointer :pointer) buffer iters (+ iters 128))
             (take-string (gtk-call "gtk_text_buffer_get_text" :pointer '(:pointer :pointer :pointer :bool)
                                    buffer iters (+ iters 128) nil)))
        (gtk-call "g_free" :void '(:pointer) iters)))))

(defmethod (setf text) (text (view text-view))
  (gtk-call "gtk_text_buffer_set_text" :void '(:pointer :string :int) (text-view-buffer view) text -1)
  text)

(defmethod apply-toolkit-initargs :after ((view text-view) initargs)
  (let ((text (getf initargs :text)))
    (when text (setf (text view) text))))

;;; Drop-downs

(declare-initargs drop-down items)

(defun drop-down-string-list (drop-down)
  "DROP-DOWN's model, which must be a GtkStringList, or NIL."
  (let ((model (gtk-call "gtk_drop_down_get_model" :pointer '(:widget) drop-down)))
    (when model
      (unless (gtk-call "g_type_check_instance_is_a" :bool '(:pointer :long)
                        model (gtk-call "gtk_string_list_get_type" :long '()))
        (error "The model of ~s is not a GtkStringList, so it has no ITEMS." drop-down))
      model)))

(defgeneric items (drop-down)
  (:documentation "The choices of DROP-DOWN, as a list of strings.")
  (:method ((drop-down drop-down))
    (with-gui ((object-connection drop-down))
      (let ((model (drop-down-string-list drop-down)))
        (when model
          (loop for i below (gtk-call "g_list_model_get_n_items" :int '(:pointer) model)
                collect (gtk-call "gtk_string_list_get_string" :string '(:pointer :int) model i)))))))

(defgeneric (setf items) (items drop-down)
  (:method (items (drop-down drop-down))
    (with-gui ((object-connection drop-down))
      (let ((model (gtk-call "gtk_string_list_new" :pointer '(:null))))
        (dolist (item items)
          (gtk-call "gtk_string_list_append" :void '(:pointer :string) model (princ-to-string item)))
        ;; The drop-down takes a reference of its own
        (gtk-call "gtk_drop_down_set_model" :void '(:widget :pointer) drop-down model)
        (gtk-call "g_object_unref" :void '(:pointer) model)))
    items))

(defgeneric selected-text (drop-down)
  (:documentation "The selected choice of DROP-DOWN, or NIL if none is selected.")
  (:method ((drop-down drop-down))
    (let ((i (selected drop-down)))
      ;; Nothing selected is GTK_INVALID_LIST_POSITION, the largest unsigned int
      (and (<= 0 i) (nth i (items drop-down))))))

(defgeneric (setf selected-text) (text drop-down)
  (:method (text (drop-down drop-down))
    (let ((i (position text (items drop-down) :test #'equal)))
      (unless i (error "~s is not one of the items of ~s." text drop-down))
      (setf (selected drop-down) i)
      text)))

(defmethod apply-toolkit-initargs :after ((drop-down drop-down) initargs)
  (destructuring-bind (&key (items nil items-p) (selected nil selected-p) &allow-other-keys) initargs
    (when items-p
      (setf (items drop-down) items)
      ;; A new model selects its first item, so select again
      (when selected-p (setf (selected drop-down) selected)))))

;;; Scales and spin buttons: a value in a range

(declare-initargs range minimum maximum step-size value)
(declare-initargs spin minimum maximum step-size)

(defgeneric adjustment-pointer (widget)
  (:method ((range range)) (gtk-call "gtk_range_get_adjustment" :pointer '(:widget) range))
  (:method ((spin spin)) (gtk-call "gtk_spin_button_get_adjustment" :pointer '(:widget) spin)))

(defun adjustment-get (widget what)
  (gtk-call (format nil "gtk_adjustment_get_~a" what) :double '(:pointer) (adjustment-pointer widget)))

(defun adjustment-set (widget what value)
  (with-gui ((object-connection widget))
    (let ((adjustment (adjustment-pointer widget)))
      (gtk-call (format nil "gtk_adjustment_set_~a" what) :void '(:pointer :double) adjustment value)
      (when (equal what "step_increment")
        (gtk-call "gtk_adjustment_set_page_increment" :void '(:pointer :double) adjustment (* 10 value)))
      ;; GTK does not move the value into a changed range by itself
      (gtk-call "gtk_adjustment_set_value" :void '(:pointer :double)
                adjustment (gtk-call "gtk_adjustment_get_value" :double '(:pointer) adjustment))))
  value)

(defmacro define-adjustment-accessor (name what documentation)
  `(progn
     (defgeneric ,name (widget)
       (:documentation ,documentation)
       (:method ((widget range)) (adjustment-get widget ,what))
       (:method ((widget spin)) (adjustment-get widget ,what)))
     (defgeneric (setf ,name) (value widget)
       (:method (value (widget range)) (adjustment-set widget ,what value))
       (:method (value (widget spin)) (adjustment-set widget ,what value)))))

(define-adjustment-accessor minimum "lower" "The smallest value of a scale or spin button.")
(define-adjustment-accessor maximum "upper" "The largest value of a scale or spin button.")
(define-adjustment-accessor step-size "step_increment"
  "How much the arrow keys change the value of a scale or spin button.")

;; Spin buttons have a value property; scales have their value in the adjustment
(defmethod value ((range range))
  (gtk-call "gtk_range_get_value" :double '(:widget) range))

(defmethod (setf value) (value (range range))
  (gtk-call "gtk_range_set_value" :void '(:widget :double) range value)
  value)

(defun apply-adjustment-initargs (widget initargs)
  (destructuring-bind (&key (minimum 0) (maximum 100) (step-size 1) value adjustment &allow-other-keys) initargs
    ;; An :ADJUSTMENT of the application's own has its range already
    (unless adjustment
      (gtk-call "gtk_adjustment_configure" :void '(:pointer :double :double :double :double :double :double)
                (adjustment-pointer widget)
                (max minimum (min maximum (or value minimum))) minimum maximum step-size (* 10 step-size) 0))))

(defmethod apply-toolkit-initargs :after ((range range) initargs)
  (apply-adjustment-initargs range initargs))

(defmethod apply-toolkit-initargs :after ((spin spin) initargs)
  (apply-adjustment-initargs spin initargs))

;;; Pictures

(declare-initargs picture filename)

(defgeneric filename (picture)
  (:documentation "The image file PICTURE shows, or NIL.")
  (:method ((picture picture))
    (let ((file (gtk-call "gtk_picture_get_file" :pointer '(:widget) picture)))
      (and file (take-string (gtk-call "g_file_get_path" :pointer '(:pointer) file))))))

(defgeneric (setf filename) (filename picture)
  (:method (filename (picture picture))
    (gtk-call "gtk_picture_set_filename" :void '(:widget :string)
              picture (and filename (uiop:native-namestring filename)))
    filename))

(defmethod apply-toolkit-initargs :after ((picture picture) initargs)
  (let ((filename (getf initargs :filename)))
    (when filename (setf (filename picture) filename))))

;;; Calendars

(declare-initargs calendar date)

(defgeneric date (calendar)
  (:documentation "The selected day of CALENDAR, as (year month day), with months from 1 to
12. SETF selects another day.")
  (:method ((calendar calendar))
    (let ((d (gtk-call "gtk_calendar_get_date" :pointer '(:widget) calendar)))
      (unwind-protect
           (list (gtk-call "g_date_time_get_year" :int '(:pointer) d)
                 (gtk-call "g_date_time_get_month" :int '(:pointer) d)
                 (gtk-call "g_date_time_get_day_of_month" :int '(:pointer) d))
        (gtk-call "g_date_time_unref" :void '(:pointer) d)))))

(defgeneric (setf date) (date calendar)
  (:method (date (calendar calendar))
    (destructuring-bind (year month day) date
      (let ((d (gtk-call "g_date_time_new_local" :pointer '(:int :int :int :int :int :double) year month day 12 0 0)))
        (unless d (error "~s is not a date." date))
        (gtk-call "gtk_calendar_set_date" :void '(:widget :pointer) calendar d)
        (gtk-call "g_date_time_unref" :void '(:pointer) d)))
    date))

(defmethod apply-toolkit-initargs :after ((calendar calendar) initargs)
  (destructuring-bind (&key date &allow-other-keys) initargs
    (when date (setf (date calendar) date))))
