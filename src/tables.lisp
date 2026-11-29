;;;; Tables: a column-view shows rows of values in columns, which the user can sort.
;;;;
;;;;   (scrolled :min-content-height 300
;;;;     (column-view :name files
;;;;                  :columns '(("Name" :expand t) ("Size" :kind :number) ("Done" :kind :check))
;;;;                  :rows '(("notes.txt" 1200 t) ("photo.jpg" 340000 nil))
;;;;                  :on-change 'file-chosen))
;;;;
;;;; Like a list-view, a column-view makes only the rows that are visible, from templates
;;;; GTK fills by itself (see lists.lisp). The items are GtkServerRows, a type in
;;;; gtk-server-jetmonk ("Rows for list models") with an id and up to 16 values, which each
;;;; column's template binds to: as a string (c0, c1, ...), a boolean (b0, ...) or a double
;;;; (d0, ...). Sorting is by GTK's own sorters on those properties, so it needs no
;;;; callbacks either.
;;;;
;;;; The model: a GListStore of rows, sorted by a GtkSortListModel with the view's sorter,
;;;; in a GtkSingleSelection. A row's id is its index in ROWS, which is also its position
;;;; in the store; positions in the selection change with the sorting, so the toolkit
;;;; reports ids, never positions.

(in-package #:cl-ez-gtk-server)

(defconstant +row-columns+ 16 "The number of values a GtkServerRow holds.")

(defparameter +cell-kinds+
  '((:text "c" nil) (:number "c" t) (:check "b" t) (:progress "d" t) (:icon "c" nil))
  "Each kind of cell: the row property its template binds to, and whether it sorts
numerically (by the d property) rather than as text.")

(defun cell-template (kind column)
  "The GtkBuilder template for the cells of COLUMN, of KIND."
  (flet ((bind (property prefix)
           (format nil "<binding name=\"~a\"><lookup name=\"~a~d\" type=\"GtkServerRow\"><lookup name=\"item\">GtkListItem</lookup></lookup></binding>"
                   property prefix column)))
    (format nil "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<interface>
  <template class=\"GtkListItem\">
    <property name=\"child\">
      ~a
    </property>
  </template>
</interface>
"
            (ecase kind
              (:text (format nil "<object class=\"GtkLabel\"><property name=\"xalign\">0</property>~a</object>"
                             (bind "label" "c")))
              (:number (format nil "<object class=\"GtkLabel\"><property name=\"xalign\">1</property><style><class name=\"numeric\"/></style>~a</object>"
                               (bind "label" "c")))
              ;; Display only: a click would change the button, but not the row
              (:check (format nil "<object class=\"GtkCheckButton\"><property name=\"halign\">center</property><property name=\"can-target\">false</property><property name=\"focusable\">false</property>~a</object>"
                              (bind "active" "b")))
              (:progress (format nil "<object class=\"GtkProgressBar\"><property name=\"valign\">center</property>~a</object>"
                                 (bind "fraction" "d")))
              (:icon (format nil "<object class=\"GtkImage\">~a</object>" (bind "icon-name" "c")))))))

(defun cell-string (value)
  "VALUE as the string a GtkServerRow holds: numbers in decimal, T as 1, NIL as empty."
  (typecase value
    (string value)
    (null "")
    ((eql t) "1")
    (integer (princ-to-string value))
    (real (format-real value))
    (t (princ-to-string value))))

(declare-initargs column-view rows columns)

(defun parse-column (spec)
  "A column spec, \"Title\" or (\"Title\" :kind :number :expand t :width 80 :sortable t), as a plist."
  (destructuring-bind (title &key (kind :text) expand width (sortable t))
      (if (listp spec) spec (list spec))
    (unless (assoc kind +cell-kinds+)
      (error "Unknown kind of column ~s; the kinds are ~{~s~^, ~}." kind (mapcar #'first +cell-kinds+)))
    (list :title (string title) :kind kind :expand expand :width width :sortable sortable)))

(defun column-view-selection (view) (getf (extra view) :selection))
(defun column-view-store (view) (getf (extra view) :store))
(defun column-count (view) (length (getf (extra view) :columns)))

(defmethod apply-toolkit-initargs :after ((view column-view) initargs)
  (destructuring-bind (&key columns rows &allow-other-keys) initargs
    (let ((columns (mapcar #'parse-column columns)))
      (when (> (length columns) +row-columns+)
        (error "A column-view has at most ~d columns." +row-columns+))
      (with-batch ((object-connection view))
        (let* ((type (gtk-call "g_type_from_name" :long '(:string) "GtkServerRow"))
               (store (gtk-call "g_list_store_new" :pointer '(:long) type))
               ;; The sort model takes over the store and a reference to the view's sorter
               (sorted (gtk-call "gtk_sort_list_model_new" :pointer '(:pointer :pointer) store
                                 (gtk-call "g_object_ref" :pointer '(:pointer)
                                           (gtk-call "gtk_column_view_get_sorter" :pointer '(:widget) view))))
               ;; The selection takes over the sort model
               (selection (gtk-call "gtk_single_selection_new" :pointer '(:pointer) sorted)))
          (gtk-call "gtk_single_selection_set_autoselect" :void '(:pointer :bool) selection nil)
          (gtk-call "gtk_single_selection_set_can_unselect" :void '(:pointer :bool) selection t)
          (gtk-call "gtk_column_view_set_model" :void '(:widget :pointer) view selection)
          (gtk-call "g_object_unref" :void '(:pointer) selection)
          (setf (extra view) (list :row-type type :store store :sorted sorted :selection selection
                                   :rows (make-array 0 :adjustable t :fill-pointer t)
                                   :columns '() :last-selected -1))
          (loop for column in columns
                for i from 0
                do (destructuring-bind (&key title kind expand width sortable) column
                     (destructuring-bind (prefix numeric) (cdr (assoc kind +cell-kinds+))
                       (declare (ignore prefix))
                       ;; The column takes over the factory
                       (let ((c (gtk-call "gtk_column_view_column_new" :pointer '(:string :pointer)
                                          title (make-row-factory (cell-template kind i)))))
                         (gtk-call "gtk_column_view_column_set_resizable" :void '(:pointer :bool) c t)
                         (when expand (gtk-call "gtk_column_view_column_set_expand" :void '(:pointer :bool) c t))
                         (when width (gtk-call "gtk_column_view_column_set_fixed_width" :void '(:pointer :int) c width))
                         (when sortable
                           ;; The sorter takes over the expression
                           (let* ((expression (gtk-call "gtk_property_expression_new" :pointer '(:long :null :string)
                                                        type (format nil "~:[c~;d~]~d" numeric i)))
                                  (sorter (if numeric
                                              (gtk-call "gtk_numeric_sorter_new" :pointer '(:pointer) expression)
                                              (gtk-call "gtk_string_sorter_new" :pointer '(:pointer) expression))))
                             (gtk-call "gtk_column_view_column_set_sorter" :void '(:pointer :pointer) c sorter)
                             (gtk-call "g_object_unref" :void '(:pointer) sorter)))
                         (gtk-call "gtk_column_view_append_column" :void '(:widget :pointer) view c)
                         (gtk-call "g_object_unref" :void '(:pointer) c)
                         (setf (getf (extra view) :columns) (append (getf (extra view) :columns) (list c)))))))))
      (when rows (setf (rows view) rows)))))

;;; Rows

(defun append-row-command (view store id row)
  (with-output-to-string (out)
    (format out "gtk_server_row_append ~d ~d" store id)
    ;; Values beyond the columns stay in Lisp only
    (loop for value in row
          repeat (column-count view)
          do (write-char #\Space out)
             (write-quoted-string (cell-string value) out))))

(defgeneric rows (view)
  (:documentation "The rows of VIEW, each a list of values, in the order they were given
(not as sorted on screen). A row can hold more values than VIEW has columns: the others
are kept for the program, and not shown.")
  (:method ((view column-view))
    (coerce (getf (extra view) :rows) 'list)))

(defgeneric (setf rows) (rows view)
  (:documentation "Replace the rows of VIEW.")
  (:method (rows (view column-view))
    (let ((connection (object-connection view))
          (vector (make-array (length rows) :adjustable t :fill-pointer 0)))
      (with-batch (connection)
        (let ((store (gtk-call "g_list_store_new" :pointer '(:long) (getf (extra view) :row-type))))
          (dolist (row rows)
            (call-gtk-expecting-ok (append-row-command view store (fill-pointer vector) row) connection)
            (vector-push-extend (copy-list row) vector))
          ;; The sort model takes a reference of its own
          (gtk-call "gtk_sort_list_model_set_model" :void '(:pointer :pointer) (getf (extra view) :sorted) store)
          (gtk-call "g_object_unref" :void '(:pointer) store)
          (setf (getf (extra view) :store) store
                (getf (extra view) :rows) vector))))
    rows))

(defgeneric add-row (view row)
  (:documentation "Add ROW, a list of values, to VIEW. Returns its index in ROWS.")
  (:method ((view column-view) row)
    (let ((rows (getf (extra view) :rows)))
      (call-gtk-expecting-ok (append-row-command view (column-view-store view) (fill-pointer rows) row)
                             (object-connection view))
      (vector-push-extend (copy-list row) rows))))

(defgeneric row-at (view index)
  (:documentation "The row of VIEW at INDEX in ROWS.")
  (:method ((view column-view) index)
    (aref (getf (extra view) :rows) index)))

(defgeneric cell (view index column)
  (:documentation "The value in COLUMN of the row at INDEX. SETF changes it on screen too.")
  (:method ((view column-view) index column)
    (nth column (row-at view index))))

(defgeneric (setf cell) (value view index column)
  (:method (value (view column-view) index column)
    (let ((row (row-at view index)))
      (unless (< -1 column (length row))
        (error "The row ~d of ~s has no column ~d." index view column))
      (when (< column (column-count view))
        (call-gtk-expecting-ok (format nil "gtk_server_row_set ~d ~d ~d ~a" (column-view-store view) index column
                                       (quote-string (cell-string value)))
                               (object-connection view)))
      (setf (nth column row) value))))

;;; Selection and sorting

(defun row-id (view position)
  "The index in ROWS of the row at POSITION on screen, or -1."
  (parse-integer-reply (call-gtk (format nil "gtk_server_row_id ~d ~d" (column-view-selection view) position)
                                 (object-connection view))
                       "gtk_server_row_id"))

(defmethod selected ((view column-view))
  (with-gui ((object-connection view))
    (let ((position (gtk-call "gtk_single_selection_get_selected" :int '(:pointer) (column-view-selection view))))
      (if (minusp position) -1 (row-id view position)))))

(defmethod (setf selected) (index (view column-view))
  (with-gui ((object-connection view))
    (let ((position (if (and index (<= 0 index))
                        (parse-integer-reply
                         (call-gtk (format nil "gtk_server_row_position ~d ~d" (column-view-selection view) index)
                                   (object-connection view))
                         "gtk_server_row_position")
                        -1)))
      (when (and index (<= 0 index) (minusp position))
        (error "~s has no row ~d." view index))
      (gtk-call "gtk_single_selection_set_selected" :void '(:pointer :int) (column-view-selection view) position)))
  index)

(defgeneric selected-row (view)
  (:documentation "The selected row of VIEW, or NIL.")
  (:method ((view column-view))
    (let ((i (selected view)))
      (and (<= 0 i) (row-at view i)))))

(defmethod changed :around ((view column-view) &key)
  ;; Sorting moves the selected row, which GTK reports as a change: report only new rows
  (let ((index (selected view)))
    (unless (eql index (getf (extra view) :last-selected))
      (setf (getf (extra view) :last-selected) index)
      (call-next-method))))

(defgeneric sort-by (view column &optional direction)
  (:documentation "Sort VIEW by COLUMN (an index), in DIRECTION :ASCENDING or :DESCENDING,
as a click on the column's title does. A COLUMN of NIL shows the rows as given.")
  (:method ((view column-view) column &optional (direction :ascending))
    (gtk-call "gtk_column_view_sort_by_column" :void '(:widget :pointer :int) view
              (and column (or (nth column (getf (extra view) :columns))
                              (error "~s has no column ~d." view column)))
              (ecase direction (:ascending 0) (:descending 1)))))

(defun column-view-row-data (connection ask)
  "The event data of a column-view's activate: :POSITION, the index in ROWS, and :ROW.
ASK sends a command and reads an integer reply."
  (let* ((*connection* connection)
         (view (find-object (funcall ask "gtk_server_callback_value 0 INT")))
         (index (row-id view (funcall ask "gtk_server_callback_value 1 INT"))))
    (list :position index :row (and (<= 0 index) (row-at view index)))))
