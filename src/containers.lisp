;;;; Containers and the widget tree: ADD-CHILD, REMOVE-CHILD and DESTROY.
;;;;
;;;; GTK4 frees a widget when the last reference to it goes. A new widget has a "floating"
;;;; reference, which its container takes over when the widget is added. Removing it from
;;;; the container drops that reference, so REMOVE-CHILD first takes a reference of its
;;;; own: the widget stays usable and can be added elsewhere. ADD-CHILD and DESTROY give
;;;; that reference back.

(in-package #:cl-ez-gtk-server)

(define-gtk-function %window-set-child "gtk_window_set_child" :void ((window :widget) (child :widget)))
(define-gtk-function %window-destroy "gtk_window_destroy" :void ((window :widget)))
(define-gtk-function %%window-set-titlebar "gtk_window_set_titlebar" :void ((window :widget) (titlebar :widget)))

(defun %window-set-titlebar (window titlebar)
  ;; GTK warns when the title bar of a window already shown changes, and then unrealizes
  ;; and maps it again itself: do that here, without the warning
  (if (gtk-call "gtk_widget_get_realized" :bool '(:widget) window)
      (let ((mapped (gtk-call "gtk_widget_get_mapped" :bool '(:widget) window)))
        (gtk-call "gtk_widget_unrealize" :void '(:widget) window)
        (%%window-set-titlebar window titlebar)
        (when mapped (gtk-call "gtk_widget_map" :void '(:widget) window)))
      (%%window-set-titlebar window titlebar)))
(define-gtk-function %scrolled-set-child "gtk_scrolled_window_set_child" :void ((scrolled :widget) (child :widget)))
(define-gtk-function %frame-set-child "gtk_frame_set_child" :void ((frame :widget) (child :widget)))
(define-gtk-function %box-append "gtk_box_append" :void ((box :widget) (child :widget)))
(define-gtk-function %box-remove "gtk_box_remove" :void ((box :widget) (child :widget)))
(define-gtk-function %grid-attach "gtk_grid_attach" :void
  ((grid :widget) (child :widget) (column :int) (row :int) (width :int) (height :int)))
(define-gtk-function %grid-remove "gtk_grid_remove" :void ((grid :widget) (child :widget)))
(define-gtk-function %object-ref "g_object_ref" :pointer ((object :widget)))
(define-gtk-function %object-ref-sink "g_object_ref_sink" :pointer ((object :widget)))
(define-gtk-function %object-unref "g_object_unref" :void ((object :widget)))

;;; Adding

(defgeneric add-child (container child &key &allow-other-keys)
  (:documentation "Add CHILD to CONTAINER. Grids take :COLUMN, :ROW, :WIDTH and :HEIGHT; the
default row is the next free one, so children without positions are stacked. Notebooks
take :TAB, the tab's text; header bars :PACK, :START, :END or :TITLE; list boxes
:POSITION. A header bar added to a window becomes its title bar."))

(defmethod add-child :before ((container gtk-object) (child gtk-object) &key)
  (when (container child)
    (error "~s is already in ~s; remove it from there first." child (container child))))

(defmethod add-child ((container gtk-object) child &key)
  (error "~s cannot contain other widgets." container))

(defun set-only-child (container child setter)
  ;; Windows, scrolled windows and frames have one child; GTK would drop the old one, so
  ;; remove it properly first
  (when (children container)
    (remove-child container (first (children container))))
  (funcall setter container child))

(defmethod add-child ((window window) child &key)
  ;; A header bar becomes the title bar; the window has one of those and one child
  (let* ((titlebar (typep child 'header-bar))
         (old (find-if (lambda (c) (eq (typep c 'header-bar) titlebar)) (children window))))
    (when old (remove-child window old))
    (if titlebar
        (%window-set-titlebar window child)
        (%window-set-child window child))))

(defmethod add-child ((scrolled scrolled) child &key)
  (set-only-child scrolled child #'%scrolled-set-child))

(defmethod add-child ((frame frame) child &key)
  (set-only-child frame child #'%frame-set-child))

(defmethod add-child ((expander expander) child &key)
  (set-only-child expander child (lambda (e c) (gtk-call "gtk_expander_set_child" :void '(:widget :widget) e c))))

(defmethod add-child ((notebook notebook) child &key (tab (format nil "Page ~d" (1+ (length (children notebook))))))
  ;; TAB is the tab's text, or a widget
  (gtk-call "gtk_notebook_append_page" :int '(:widget :widget :pointer) notebook child
            (if (stringp tab) (gtk-call "gtk_label_new" :pointer '(:string) tab) tab)))

(defmethod add-child ((paned paned) child &key)
  ;; The first child goes at the start (left or top), the second at the end
  (cond ((null (gtk-call "gtk_paned_get_start_child" :pointer '(:widget) paned))
         (gtk-call "gtk_paned_set_start_child" :void '(:widget :widget) paned child))
        ((null (gtk-call "gtk_paned_get_end_child" :pointer '(:widget) paned))
         (gtk-call "gtk_paned_set_end_child" :void '(:widget :widget) paned child))
        (t (error "~s has two children already." paned))))

(defmethod add-child ((bar header-bar) child &key (pack :start))
  ;; :PACK :START or :END: at the left or right end of the bar; :TITLE: instead of the title
  (ecase pack
    (:start (gtk-call "gtk_header_bar_pack_start" :void '(:widget :widget) bar child))
    (:end (gtk-call "gtk_header_bar_pack_end" :void '(:widget :widget) bar child))
    (:title (let ((old (title-widget bar)))
              (when old (remove-child bar old)))
            (gtk-call "gtk_header_bar_set_title_widget" :void '(:widget :widget) bar child))))

(defmethod add-child ((box box) child &key)
  (%box-append box child))

(defmethod add-child ((grid grid) child &key (column 0) (row (length (children grid))) (width 1) (height 1))
  (%grid-attach grid child column row width height))

(defmethod add-child :after ((container gtk-object) (child gtk-object) &key)
  (setf (container child) container
        (children container) (append (children container) (list child)))
  ;; The container holds a reference now; give back the toolkit's own
  (when (extra-reference child)
    (%object-unref child)
    (setf (extra-reference child) nil))
  child)

;;; Removing

(defgeneric remove-child (container child)
  (:documentation "Remove CHILD from CONTAINER. CHILD stays usable and can be added again."))

(defmethod remove-child :before ((container gtk-object) (child gtk-object))
  (unless (eq (container child) container)
    (error "~s is not in ~s." child container))
  ;; Keep the widget alive when the container lets go of it
  (unless (extra-reference child)
    (%object-ref child)
    (setf (extra-reference child) t)))

(defmethod remove-child ((window window) child)
  (if (typep child 'header-bar)
      (%window-set-titlebar window nil)
      (%window-set-child window nil)))

(defmethod remove-child ((scrolled scrolled) child)
  (%scrolled-set-child scrolled nil))

(defmethod remove-child ((frame frame) child)
  (%frame-set-child frame nil))

(defmethod remove-child ((expander expander) child)
  (gtk-call "gtk_expander_set_child" :void '(:widget :widget) expander nil))

(defmethod remove-child ((notebook notebook) child)
  (gtk-call "gtk_notebook_remove_page" :void '(:widget :int) notebook
            (gtk-call "gtk_notebook_page_num" :int '(:widget :widget) notebook child)))

(defmethod remove-child ((paned paned) child)
  (if (eql (gtk-call "gtk_paned_get_start_child" :pointer '(:widget) paned) (gtk-object-handle child))
      (gtk-call "gtk_paned_set_start_child" :void '(:widget :widget) paned nil)
      (gtk-call "gtk_paned_set_end_child" :void '(:widget :widget) paned nil)))

(defmethod remove-child ((bar header-bar) child)
  (if (eql (gtk-call "gtk_header_bar_get_title_widget" :pointer '(:widget) bar) (gtk-object-handle child))
      (gtk-call "gtk_header_bar_set_title_widget" :void '(:widget :widget) bar nil)
      (gtk-call "gtk_header_bar_remove" :void '(:widget :widget) bar child)))

(defmethod remove-child ((box box) child)
  (%box-remove box child))

(defmethod remove-child ((grid grid) child)
  (%grid-remove grid child))

(defmethod remove-child :after ((container gtk-object) (child gtk-object))
  (setf (container child) nil
        (children container) (remove child (children container))))

;;; Destroying

(defgeneric destroy (object)
  (:documentation "Destroy OBJECT's GTK object, and the widgets it contains. The Lisp
instances stay, but cannot be used anymore."))

(defmethod destroy ((object gtk-object))
  ;; An object the toolkit did not create: only forget it
  (forget-object object))

;; Destroying holds the connection's lock, so the event loop thread never sees an object
;; half destroyed, for example a canvas whose memory is gone but whose handle is not
(defmethod destroy :around ((object gtk-object))
  (with-gui ((object-connection object))
    (call-next-method)))

(defmethod destroy ((widget widget))
  (when (gtk-object-handle widget)
    (cond ((container widget)
           ;; REMOVE-CHILD takes a reference, which is then the last one
           (remove-child (container widget) widget)
           (%object-unref widget)
           (setf (extra-reference widget) nil))
          ((extra-reference widget)
           (%object-unref widget)
           (setf (extra-reference widget) nil))
          (t
           ;; Never added: the reference is still floating
           (%object-ref-sink widget)
           (%object-unref widget)))
    (forget-object widget)))

(defmethod destroy ((window window))
  (when (gtk-object-handle window)
    (%window-destroy window)
    (forget-object window)))

;;; Notebooks

(defgeneric tab-label (notebook child)
  (:documentation "The text on CHILD's tab in NOTEBOOK. SETF changes it.")
  (:method ((notebook notebook) child)
    (gtk-call "gtk_notebook_get_tab_label_text" :string '(:widget :widget) notebook child)))

(defgeneric (setf tab-label) (text notebook child)
  (:method (text (notebook notebook) child)
    (gtk-call "gtk_notebook_set_tab_label_text" :void '(:widget :widget :string) notebook child text)
    text))

(defgeneric current-child (notebook)
  (:documentation "The child whose tab is shown. SETF shows another one.")
  (:method ((notebook notebook))
    (let ((i (page notebook)))
      (and (<= 0 i) (nth i (children notebook))))))

(defgeneric (setf current-child) (child notebook)
  (:method (child (notebook notebook))
    (setf (page notebook) (or (position child (children notebook))
                              (error "~s is not in ~s." child notebook)))
    child))
