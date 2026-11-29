;;;; Lists: a list-view shows a list of strings; a list-box (further down) shows rows of
;;;; any widgets.
;;;;
;;;;   (scrolled :min-content-height 200
;;;;     (list-view :name fruit :items '("Apple" "Banana" "Cherry") :on-change 'fruit-chosen))
;;;;
;;;; A GtkListView creates and fills its rows while it is drawn, through a factory, which
;;;; normally calls back into the program for each row. GTK-server cannot answer such
;;;; calls from Lisp in time, so the rows come from a GtkBuilderListItemFactory instead:
;;;; a template whose label is bound to the item's string, which GTK fills by itself. The
;;;; items are a GtkStringList inside a GtkSingleSelection. Scrolling costs no calls at
;;;; all, however long the list.

(in-package #:cl-ez-gtk-server)

(defparameter *list-row-template*
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<interface>
  <template class=\"GtkListItem\">
    <property name=\"child\">
      <object class=\"GtkLabel\">
        <property name=\"xalign\">0</property>
        <binding name=\"label\">
          <lookup name=\"string\" type=\"GtkStringObject\">
            <lookup name=\"item\">GtkListItem</lookup>
          </lookup>
        </binding>
      </object>
    </property>
  </template>
</interface>
"
  "The GtkBuilder template for a row of a list-view: a label showing the item's string.")

(declare-initargs list-view items selected)

(defun make-row-factory (template)
  "A GtkBuilderListItemFactory making rows from TEMPLATE, a GtkBuilder UI string."
  (let ((bytes (gtk-call "g_bytes_new" :pointer '(:string :long)
                         template (utf-8-length template))))
    (prog1 (gtk-call "gtk_builder_list_item_factory_new_from_bytes" :pointer '(:null :pointer) bytes)
      (gtk-call "g_bytes_unref" :void '(:pointer) bytes))))

(defun utf-8-length (string)
  "The number of bytes STRING takes in UTF-8."
  (loop for c across string
        for code = (char-code c)
        sum (cond ((< code #x80) 1) ((< code #x800) 2) ((< code #x10000) 3) (t 4))))

(defun list-view-selection (list-view)
  "LIST-VIEW's GtkSingleSelection."
  (gtk-call "gtk_list_view_get_model" :pointer '(:widget) list-view))

(defun list-view-strings (list-view)
  "LIST-VIEW's GtkStringList."
  (gtk-call "gtk_single_selection_get_model" :pointer '(:pointer) (list-view-selection list-view)))

(defmethod apply-toolkit-initargs :after ((list-view list-view) initargs)
  (destructuring-bind (&key items (selected nil selected-p) model factory &allow-other-keys) initargs
    (with-batch ((object-connection list-view))
      (unless model
        (let ((selection (gtk-call "gtk_single_selection_new" :pointer '(:pointer)
                                   ;; The selection takes over the string list
                                   (gtk-call "gtk_string_list_new" :pointer '(:null)))))
          ;; Nothing is selected until the user (or the program) selects something
          (gtk-call "gtk_single_selection_set_autoselect" :void '(:pointer :bool) selection nil)
          (gtk-call "gtk_single_selection_set_can_unselect" :void '(:pointer :bool) selection t)
          (gtk-call "gtk_list_view_set_model" :void '(:widget :pointer) list-view selection)
          (gtk-call "g_object_unref" :void '(:pointer) selection)))
      (unless factory
        (let ((factory (make-row-factory *list-row-template*)))
          (gtk-call "gtk_list_view_set_factory" :void '(:widget :pointer) list-view factory)
          (gtk-call "g_object_unref" :void '(:pointer) factory))))
    (when items (setf (items list-view) items))
    (when selected-p (setf (selected list-view) selected))))

(defmethod items ((list-view list-view))
  (with-gui ((object-connection list-view))
    (let ((strings (list-view-strings list-view)))
      (loop for i below (gtk-call "g_list_model_get_n_items" :int '(:pointer) strings)
            collect (gtk-call "gtk_string_list_get_string" :string '(:pointer :int) strings i)))))

(defmethod (setf items) (items (list-view list-view))
  (with-batch ((object-connection list-view))
    (let ((strings (gtk-call "gtk_string_list_new" :pointer '(:null))))
      (dolist (item items)
        (gtk-call "gtk_string_list_append" :void '(:pointer :string) strings (princ-to-string item)))
      ;; The selection takes a reference of its own
      (gtk-call "gtk_single_selection_set_model" :void '(:pointer :pointer) (list-view-selection list-view) strings)
      (gtk-call "g_object_unref" :void '(:pointer) strings)))
  items)

(defmethod selected ((list-view list-view))
  ;; Nothing selected is GTK_INVALID_LIST_POSITION, read as -1, like a drop-down's
  (gtk-call "gtk_single_selection_get_selected" :int '(:pointer) (list-view-selection list-view)))

(defmethod (setf selected) (position (list-view list-view))
  (gtk-call "gtk_single_selection_set_selected" :void '(:pointer :int)
            (list-view-selection list-view) (or position -1))
  position)

(defmethod selected-text ((list-view list-view))
  (let ((i (selected list-view)))
    (and (<= 0 i) (gtk-call "gtk_string_list_get_string" :string '(:pointer :int)
                            (list-view-strings list-view) i))))

(defmethod (setf selected-text) (text (list-view list-view))
  (let ((i (position text (items list-view) :test #'equal)))
    (unless i (error "~s is not one of the items of ~s." text list-view))
    (setf (selected list-view) i)
    text))

;;; List boxes: a list of rows that are ordinary widgets
;;;
;;;   (scrolled :min-content-height 200
;;;     (list-box :name tasks :on-activate 'task-chosen
;;;       (row (check :on-toggle 'task-done) "Water the plants")
;;;       (row (check :on-toggle 'task-done) "Write the report")))
;;;
;;; Each child is a row, and can contain anything, with events of its own. GTK puts each
;;; child into a GtkListBoxRow, which the toolkit keeps out of sight: CHILDREN, positions
;;; and the event data are about the children themselves. Every row is made of real
;;; widgets, so a list-box suits hundreds of rows, not tens of thousands; build many at
;;; once inside WITH-BATCH.

(define-gtk-function %list-box-insert "gtk_list_box_insert" :void
  ((list-box :widget) (child :widget) (position :int)))
(define-gtk-function %list-box-remove "gtk_list_box_remove" :void ((list-box :widget) (row :pointer)))
(define-gtk-function %list-box-row-at-index "gtk_list_box_get_row_at_index" :pointer
  ((list-box :widget) (position :int)))
(define-gtk-function %list-box-row-set-child "gtk_list_box_row_set_child" :void ((row :pointer) (child :widget)))

(defmethod add-child ((list-box list-box) child &key (position -1))
  (%list-box-insert list-box child position))

(defmethod add-child :around ((list-box list-box) child &key (position -1))
  (call-next-method)
  ;; CHILDREN is in the order of the rows
  (let ((others (remove child (children list-box))))
    (when (< -1 position (length others))
      (setf (children list-box) (append (subseq others 0 position) (list child) (nthcdr position others)))))
  child)

(defmethod remove-child ((list-box list-box) child)
  ;; GTK removes the row, which would take the child with it: take the child out first
  (let ((row (%list-box-row-at-index list-box (position child (children list-box)))))
    (%list-box-row-set-child row nil)
    (%list-box-remove list-box row)))

(defmethod selected ((list-box list-box))
  (let ((row (gtk-call "gtk_list_box_get_selected_row" :pointer '(:widget) list-box)))
    (if row (gtk-call "gtk_list_box_row_get_index" :int '(:pointer) row) -1)))

(defmethod (setf selected) (position (list-box list-box))
  (if (and position (<= 0 position))
      (let ((row (%list-box-row-at-index list-box position)))
        (unless row (error "~s has no row ~d." list-box position))
        (gtk-call "gtk_list_box_select_row" :void '(:widget :pointer) list-box row))
      (gtk-call "gtk_list_box_unselect_all" :void '(:widget) list-box))
  position)

(defgeneric selected-child (list-box)
  (:documentation "The child of LIST-BOX whose row is selected, or NIL.")
  (:method ((list-box list-box))
    (let ((i (selected list-box)))
      (and (<= 0 i) (nth i (children list-box))))))

(defgeneric (setf selected-child) (child list-box)
  (:documentation "Select CHILD's row of LIST-BOX; NIL selects nothing.")
  (:method (child (list-box list-box))
    (setf (selected list-box)
          (and child (or (position child (children list-box))
                         (error "~s is not in ~s." child list-box))))
    child))

(defgeneric selected-children (list-box)
  (:documentation "The children of LIST-BOX whose rows are selected, in order: with
:SELECTION-MODE :MULTIPLE there can be several.")
  (:method ((list-box list-box))
    (with-gui ((object-connection list-box))
      (loop for child in (children list-box)
            for i from 0
            when (gtk-call "gtk_list_box_row_is_selected" :bool '(:pointer)
                           (%list-box-row-at-index list-box i))
              collect child))))
