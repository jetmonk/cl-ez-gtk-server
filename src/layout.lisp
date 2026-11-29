;;;; Layer 4: windows and the layout language.
;;;;
;;;;   (define-window greeter ()
;;;;     ((greetings :initform 0))              ; the application's state: ordinary slots
;;;;     (:title "Greeter")
;;;;     (:default-size 360 140)
;;;;     (:layout
;;;;       (column
;;;;         (row "Name:" (entry :name name :expand t :on-activate 'greet))
;;;;         (button :label "Greet" :on-click 'greet)
;;;;         (label :name result))))
;;;;
;;;;   (open-window 'greeter)
;;;;
;;;; A layout form is (class initargs... children...). Each named part becomes a slot of
;;;; the window, with a reader of the same name: (result w). A string is a label.

(in-package #:cl-ez-gtk-server)

;;; Rows and columns: boxes with an orientation and some spacing

(defclass row (box) ()
  (:default-initargs :orientation :horizontal :spacing 6)
  (:documentation "A horizontal box, with 6 pixels between its children."))

(defclass column (box) ()
  (:default-initargs :orientation :vertical :spacing 6)
  (:documentation "A vertical box, with 6 pixels between its children."))

;;; The toolkit's initargs for every widget

(define-gtk-function %widget-add-css-class "gtk_widget_add_css_class" :void ((widget :widget) (css-class :string)))

(defgeneric apply-toolkit-initargs (object initargs)
  (:documentation "Handle the initargs of OBJECT that are not GTK properties, after its GTK
object was created and before its events are connected. Classes with initargs of their
own add :AFTER methods (widgets.lisp)."))

(defmethod apply-toolkit-initargs ((object gtk-object) initargs)
  ;; :NAME names the object (see PART-NAME), :MARGIN sets all four margins, :CSS-CLASS
  ;; adds one CSS class or a list of them, :EXPAND makes the widget expand both ways
  (destructuring-bind (&key name margin css-class expand &allow-other-keys) initargs
    (when name (setf (part-name object) name))
    (when (or margin css-class expand)
      (unless (typep object 'widget)
        (error "~s is not a widget, so :MARGIN, :CSS-CLASS and :EXPAND do not apply." object))
      (when margin
        (setf (margin-top object) margin (margin-bottom object) margin
              (margin-start object) margin (margin-end object) margin))
      (when expand
        (setf (hexpand object) t (vexpand object) t))
      (dolist (c (if (listp css-class) css-class (list css-class)))
        (%widget-add-css-class object c)))))

;;; Compiling layout forms

(defparameter +placement-keys+ '(:column :row :width :height :tab :pack :position)
  "Keys of a layout form that place the child in its container (grids) instead of
being initargs.")

(defun layout-class (symbol)
  "The class a layout form names: SYMBOL itself, or the toolkit's class of that name, so
(label ...) works in any package."
  ;; A class the application defines may not be known yet while its file is compiled, so
  ;; an unknown name is kept as it is; MAKE-INSTANCE reports it if it is not a class.
  (cond ((find-class symbol nil) symbol)
        ((let ((ours (find-symbol (symbol-name symbol) '#:cl-ez-gtk-server)))
           (and ours (find-class ours nil) ours)))
        (t symbol)))

(defun parse-layout-form (form)
  "FORM's class, initargs, placement and children, as four values."
  (destructuring-bind (class &rest rest) form
    (let ((initargs '()) (placement '()))
      (loop while (and rest (keywordp (first rest)))
            do (let ((key (pop rest)))
                 (unless rest (error "The initarg ~s in ~s has no value." key form))
                 (let ((value (pop rest)))
                   (if (member key +placement-keys+)
                       (setf placement (append placement (list key value)))
                       (setf initargs (append initargs (list key value)))))))
      (values (layout-class class) initargs placement rest))))

(defun layout-part-names (form)
  "The :NAMEs in a layout FORM, outermost first."
  (when (consp form)
    (multiple-value-bind (class initargs placement children) (parse-layout-form form)
      (declare (ignore class placement))
      (let ((name (getf initargs :name)))
        (append (and name (list name))
                (loop for child in children append (layout-part-names child)))))))

(defun compile-layout (form window-var)
  "Code that creates the widgets of FORM, stores named parts in WINDOW-VAR's slots, and
returns the outermost widget. Its placement keys are the second value."
  (if (stringp form)
      (values `(make-instance 'label :label ,form :halign :start) '())
      (multiple-value-bind (class initargs placement children) (parse-layout-form form)
        (let ((object (gensym "PART"))
              (name (getf initargs :name)))
          (values
           `(let ((,object (make-instance ',class
                                          ,@(loop for (key value) on initargs by #'cddr
                                                  ;; a part name is a symbol, not evaluated
                                                  append (list key (if (eq key :name) `',value value))))))
              ,@(when name `((setf (slot-value ,window-var ',name) ,object)))
              ,@(loop for child in children
                      collect (multiple-value-bind (code child-placement) (compile-layout child window-var)
                                `(add-child ,object ,code ,@child-placement)))
              ,object)
           placement)))))

;;; Windows

(defgeneric build-layout (window)
  (:documentation "Create WINDOW's contents. DEFINE-WINDOW defines a method for a window
class with a :LAYOUT; it runs when the window is created.")
  (:method ((window window)) nil))

(defmethod initialize-instance :after ((window window) &key)
  ;; Runs after the window's GTK object was created (the :after method of GTK-OBJECT
  ;; is less specific, so it runs first)
  (when (gtk-object-handle window)
    (build-layout window)))

(defmacro define-window (name superclasses slots &rest options)
  "Define the window class NAME (a subclass of WINDOW, or of SUPERCLASSES) with the
application's SLOTS and these OPTIONS:

  (:layout form)          the window's contents, see the layout language above;
                          each part with a :NAME becomes a slot with a reader
  (:header-bar form)      a header-bar form, which becomes the window's title bar
  (:default-size w h)     the window's initial size
  (:documentation string)
  (:initarg value)        any other option is a default initarg, like (:title \"Greeter\")

The outermost container of the layout gets a margin of 12 unless it has one."
  (let* ((layout (second (assoc :layout options)))
         (header-bar (second (assoc :header-bar options)))
         (size (rest (assoc :default-size options)))
         (documentation (second (assoc :documentation options)))
         (initargs (loop for option in options
                         unless (member (first option) '(:layout :header-bar :default-size :documentation))
                           append (list (first option) (second option))))
         (layout (if (and (consp layout) (not (member :margin (nth-value 1 (parse-layout-form layout)))))
                     (list* (first layout) :margin 12 (rest layout))
                     layout))
         (parts (append (layout-part-names header-bar) (layout-part-names layout)))
         (window-var (gensym "WINDOW")))
    (dolist (part parts)
      ;; Each part becomes a reader, which cannot be a standard function like SEARCH
      (when (eq (symbol-package part) (find-package '#:common-lisp))
        (error "~s cannot be the :NAME of a part of ~s: it is a Common Lisp symbol." part name)))
    `(progn
       (defclass ,name ,(or superclasses '(window))
         (,@slots
          ,@(mapcar (lambda (part) `(,part :initform nil :reader ,part)) parts))
         (:default-initargs ,@(when size `(:default-width ,(first size) :default-height ,(second size)))
                            ,@initargs)
         ,@(when documentation `((:documentation ,documentation))))
       ,@(when (or layout header-bar)
           `((defmethod build-layout ((,window-var ,name))
               ,@(when header-bar `((add-child ,window-var ,(compile-layout header-bar window-var))))
               ,@(when layout `((add-child ,window-var ,(compile-layout layout window-var)))))))
       ',name)))

(defun open-window (class &rest initargs)
  "Create a window of CLASS with INITARGS, show it, and return it."
  (let ((window (apply #'make-instance class initargs)))
    (setf (visible window) t)
    window))
