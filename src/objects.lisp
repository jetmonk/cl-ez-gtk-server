;;;; Layer 2: the object model.
;;;;
;;;; Every GTK class the toolkit knows is a CLOS class, defined with DEFINE-GTK-CLASS
;;;; (most of them in generated/gtk-classes.lisp). Its GTK properties are reached through
;;;; generated accessor methods: (label b) reads with the property's getter function,
;;;; (setf (label b) "OK") writes with g_object_set. Properties are not slots: always use
;;;; the accessors, never SLOT-VALUE.
;;;;
;;;; (make-instance 'label :label "Hi") creates the GTK object. An instance remembers its
;;;; handle, and each connection maps handles back to instances, so objects GTK returns
;;;; (a widget's parent, a window's child) come back as the same Lisp instances.

(in-package #:cl-ez-gtk-server)

;;; Descriptions of properties and classes

(defstruct (property-spec (:constructor %make-property-spec))
  lisp-name gtk-name type enum object-type getter getter-type getter-frees
  read-only write-only construct-only
  (getter-function nil))   ; the GTK-FUNCTION for the getter, made on first use

(defun make-property-spec (lisp-name &key property type enum object-type getter getter-type getter-frees
                                       read-only write-only construct-only)
  (%make-property-spec :lisp-name lisp-name :gtk-name property :type type :enum enum
                       :object-type object-type :getter getter :getter-type getter-type
                       :getter-frees getter-frees :read-only read-only :write-only write-only
                       :construct-only construct-only))

(defstruct class-info
  name gtk-type get-type abstract parent
  (properties '())            ; this class's own properties
  (all-properties nil)        ; own and inherited, computed on first use
  (initargs nil)              ; keyword -> PROPERTY-SPEC, computed on first use
  (get-type-function nil))

(defvar *class-infos* (make-hash-table) "Lisp class name -> CLASS-INFO.")

(defun find-class-info (name)
  (gethash name *class-infos*))

(defun class-all-properties (info)
  (or (class-info-all-properties info)
      (setf (class-info-all-properties info)
            (append (class-info-properties info)
                    (let ((parent (and (class-info-parent info) (find-class-info (class-info-parent info)))))
                      (and parent (class-all-properties parent)))))))

(defun class-initargs (info)
  "Keyword -> PROPERTY-SPEC for the properties that can be given as initargs."
  (or (class-info-initargs info)
      (let ((table (make-hash-table)))
        (dolist (spec (reverse (class-all-properties info)))
          (unless (property-spec-read-only spec)
            (setf (gethash (intern (symbol-name (property-spec-lisp-name spec)) :keyword) table) spec)))
        (setf (class-info-initargs info) table))))

(defun find-property-spec (class-name lisp-name)
  "The PROPERTY-SPEC of CLASS-NAME's own property LISP-NAME."
  (or (find lisp-name (class-info-properties (find-class-info class-name)) :key #'property-spec-lisp-name)
      (error "~s has no property ~s" class-name lisp-name)))

;;; The root class

(defclass gtk-object ()
  ((handle :initarg :handle :initform nil :reader gtk-object-handle
           :documentation "The GTK-server handle, NIL once the object is destroyed.")
   (connection :initform nil :reader object-connection)
   (container :initform nil :accessor container
              :documentation "The container this widget was added to with ADD-CHILD.")
   (children :initform '() :accessor children
             :documentation "The widgets added to this container with ADD-CHILD, in order.")
   (extra-reference :initform nil :accessor extra-reference
                    :documentation "True while the toolkit holds a GTK reference of its own, so a
widget removed from its container stays alive.")
   (handlers :initform '() :accessor handlers
             :documentation "Event handlers: (initarg . function), like (:on-click . greet).")
   (part-name :initform nil :accessor part-name
              :documentation "The :NAME the object was given, like RESULT in a window's layout.")
   (connected-events :initform '() :accessor connected-events
                     :documentation "The events whose GTK signal is connected.")
   (controllers :initform '() :accessor controllers
                :documentation "The GTK event controllers added for events: (kind . handle).")
   (extra :initform '() :accessor extra
          :documentation "What the toolkit keeps for some kinds of object, as a property list,
like a column-view's rows and models."))
  (:documentation "Any GTK object. Make an instance of a subclass to create a GTK object, or
give :HANDLE to wrap an existing one."))

(defgeneric gtk-class-info (object)
  (:documentation "The CLASS-INFO of the nearest GTK class of OBJECT, or NIL.")
  (:method ((object gtk-object)) nil))

(defmethod object-handle ((object gtk-object))
  (or (gtk-object-handle object)
      (error "~s has no GTK object anymore: it was destroyed." object)))

(defmethod print-object ((object gtk-object) stream)
  (print-unreadable-object (object stream :type t)
    (when (part-name object)
      (format stream "~s " (part-name object)))
    (if (gtk-object-handle object)
        (format stream "~d" (gtk-object-handle object))
        (write-string "destroyed" stream))))

;;; The handle table

(defun register-object (object)
  (setf (gethash (gtk-object-handle object) (connection-objects (object-connection object))) object))

(defgeneric object-forgotten (object)
  (:documentation "Called when OBJECT's GTK object is gone, before its handle is cleared.
Methods release what the Lisp side holds for it, like a canvas's memory.")
  (:method ((object gtk-object)) nil))

(defun forget-object (object)
  "Forget OBJECT and the widgets it contains: their GTK objects are gone."
  (dolist (child (children object)) (forget-object child))
  (when (gtk-object-handle object)
    (object-forgotten object)
    (remhash (gtk-object-handle object) (connection-objects (object-connection object)))
    (setf (slot-value object 'handle) nil)))

;;; Calling GTK

(defun gtk-call (c-name result types &rest values)
  "Call the C function C-NAME, which returns RESULT, with VALUES of the argument TYPES, and
return its result. Types are :int, :long, :double, :bool, :string, :widget (a toolkit
object or a handle), :pointer (a handle) and :void (as RESULT only); :null passes NULL
and takes no value. For a function called often, DEFINE-GTK-FUNCTION gives it a name.

  (gtk-call \"gtk_widget_get_width\" :int '(:widget) button)"
  (call-gtk-function (cached-gtk-function c-name result types nil) values))

(defun tagged-name (c-name types)
  "C-NAME with an @ tag naming TYPES, like g_object_set@int. GTK-server keeps one
definition per name, so without tags g_object_set would be redefined whenever the type
of the value changes; tagged names all call the same C function (gtk-server-jetmonk,
\"Definition names with @ tags\")."
  (format nil "~a@~{~(~a~)~^-~}" c-name types))

(defvar *gtk-functions* (make-hash-table :test 'equal)
  "(c-name result types variadic) -> GTK-FUNCTION, for functions called by the object model.")

(defun cached-gtk-function (c-name result types variadic)
  (let ((key (list c-name result types variadic)))
    (or (gethash key *gtk-functions*)
        (setf (gethash key *gtk-functions*) (make-gtk-function c-name result types "NONE" variadic)))))

(defun class-gtype (info connection)
  "The GType of INFO's class in CONNECTION's GTK-server, from its get_type function."
  (let ((table (connection-gtypes connection)))
    (or (gethash (class-info-gtk-type info) table)
        (setf (gethash (class-info-gtk-type info) table)
              (gtk-call (class-info-get-type info) :long '())))))

(defun find-object (handle &optional (connection *connection*))
  "The Lisp instance for HANDLE: the one the toolkit made, or a new instance of the nearest
class the toolkit knows, found from the object's GType. NIL for a NULL handle."
  (when handle
    (or (gethash handle (connection-objects connection))
        (make-instance (object-class-for-handle handle) :handle handle))))

(defun object-class-for-handle (handle)
  (let ((gtype (gtk-call "g_type_from_name" :long '(:string)
                         (gtk-call "g_type_name_from_instance" :string '(:widget) handle))))
    (loop until (zerop gtype)
          do (let* ((name (gtk-call "g_type_name" :string '(:long) gtype))
                    (info (loop for i being the hash-values of *class-infos*
                                thereis (and (equal (class-info-gtk-type i) name) i))))
               (when info (return-from object-class-for-handle (class-info-name info)))
               (setf gtype (gtk-call "g_type_parent" :long '(:long) gtype))))
    'gtk-object))

;;; Converting property values

(defun property-set-type (spec)
  "The type g_object_set needs for SPEC's value. Floats are passed as double."
  (let ((type (property-spec-type spec)))
    (if (eq type :float) :double type)))

(defun value-to-gtk (spec value)
  (if (property-spec-enum spec)
      (enum-value (property-spec-enum spec) value)
      value))

(defun value-from-gtk (spec raw connection)
  (cond ((property-spec-enum spec) (enum-from-value (property-spec-enum spec) raw))
        ((eq (property-spec-type spec) :widget) (find-object raw connection))
        (t raw)))

;;; Reading and writing properties

(defun write-property (object spec value)
  "Set OBJECT's property SPEC to VALUE with g_object_set, and return VALUE."
  (when (property-spec-read-only spec)
    (error "The property ~a of ~s cannot be written." (property-spec-gtk-name spec) object))
  (when (and (property-spec-construct-only spec) (gtk-object-handle object))
    (error "The property ~a can only be given when ~s is created, as the initarg ~s."
           (property-spec-gtk-name spec) object
           (intern (symbol-name (property-spec-lisp-name spec)) :keyword)))
  (call-gtk-function (cached-gtk-function (tagged-name "g_object_set" (list (property-set-type spec))) :void
                                          (list :widget :string (property-set-type spec) :null) 2)
                     (list object (property-spec-gtk-name spec) (value-to-gtk spec value))
                     (object-connection object))
  value)

(defparameter +output-types+
  '((:int . :ptr-int) (:bool . :ptr-bool) (:long . :ptr-long) (:double . :ptr-double)))

(defun read-property (object spec)
  "OBJECT's property SPEC, read with its getter function, or with g_object_get for numbers
and booleans without one."
  (when (property-spec-write-only spec)
    (error "The property ~a of ~s cannot be read." (property-spec-gtk-name spec) object))
  (let* ((connection (object-connection object))
         (raw (if (property-spec-getter spec)
                  (call-gtk-function (or (property-spec-getter-function spec)
                                         (setf (property-spec-getter-function spec)
                                               (make-gtk-function (property-spec-getter spec)
                                                                  (or (property-spec-getter-type spec)
                                                                      (property-spec-type spec))
                                                                  '(:widget) "NONE" nil)))
                                     (list object) connection)
                  (read-property-with-object-get object spec connection))))
    (value-from-gtk spec raw connection)))

(defun read-property-with-object-get (object spec connection)
  (let ((output (cdr (assoc (property-spec-type spec) +output-types+))))
    (unless output
      ;; GTK-server cuts strings from output arguments to 31 characters and leaks them
      (error 'property-not-readable :object object :property (property-spec-gtk-name spec)))
    (multiple-value-bind (reply command)
        (call-gtk-function-reply (cached-gtk-function (tagged-name "g_object_get" (list output)) :void
                                                      (list :widget :string output :null) 2)
                                 (list object (property-spec-gtk-name spec))
                                 connection)
      (decode-result (string-trim " " reply) (property-spec-type spec) command))))

;;; Creating GTK objects

(defmethod initialize-instance :after ((object gtk-object) &rest initargs)
  (let ((connection (or *connection* (error 'no-gtk-server))))
    (setf (slot-value object 'connection) connection)
    (if (gtk-object-handle object)
        (register-object object)
        (create-gtk-object object initargs connection))))

(defun create-gtk-object (object initargs connection)
  (let ((info (gtk-class-info object)))
    (unless info
      (error "~s is not a GTK class, so it cannot be created; give :HANDLE to wrap an existing object."
             (class-name (class-of object))))
    (when (class-info-abstract info)
      (error "~a is abstract: make an instance of one of its subclasses." (class-info-gtk-type info)))
    ;; Property initargs, in the order given: construct-only ones go to g_object_new
    (let ((table (class-initargs info))
          (construct '()) (later '()))
      (loop for (key value) on initargs by #'cddr
            for spec = (gethash key table)
            when spec
              do (if (property-spec-construct-only spec)
                     (push (cons spec value) construct)
                     (push (cons spec value) later)))
      (let* ((construct (nreverse construct))
             (types (append (list :long)
                            (if construct
                                (loop for (spec) in construct collect :string collect (property-set-type spec))
                                (list :null))
                            (when construct (list :null))))
             (values (cons (class-gtype info connection)
                           (loop for (spec . value) in construct
                                 collect (property-spec-gtk-name spec) collect (value-to-gtk spec value))))
             (handle (call-gtk-function (cached-gtk-function (tagged-name "g_object_new" (rest types)) :widget types 2)
                                        values connection)))
        (unless handle
          (error "GTK could not create a ~a." (class-info-gtk-type info)))
        (setf (slot-value object 'handle) handle)
        (register-object object)
        (loop for (spec . value) in (nreverse later)
              do (write-property object spec value))
        ;; :name, :margin, :css-class, :expand (layout.lisp)
        (apply-toolkit-initargs object initargs)
        ;; Handlers and signals (events.lisp)
        (connect-events-for-new-object object initargs)))))

;; The toolkit's own initargs, valid for every object: event handlers (events.lisp) and
;; the layout initargs (layout.lisp). One method declares them all; a second
;; INITIALIZE-INSTANCE :BEFORE method on GTK-OBJECT would replace this one.
(defmethod initialize-instance :before ((object gtk-object)
                                        &key on-click on-activate on-toggle on-change on-close
                                          on-press on-release on-motion on-key on-scroll
                                          name margin css-class expand)
  (declare (ignore on-click on-activate on-toggle on-change on-close
                   on-press on-release on-motion on-key on-scroll name margin css-class expand)))

;;; Generic property access

(defun object-property-spec (object name type)
  (or (let ((info (gtk-class-info object)))
        (and info (find name (class-all-properties info) :key #'property-spec-gtk-name :test #'equal)))
      (if type
          (%make-property-spec :lisp-name nil :gtk-name name :type type)
          (error "~s has no known property ~a; give its type." object name))))

(defun property (object name &optional type)
  "OBJECT's GTK property NAME (a string like \"margin-start\"). TYPE is needed only for
properties the toolkit does not know."
  (read-property object (object-property-spec object name type)))

(defun (setf property) (value object name &optional type)
  (write-property object (object-property-spec object name type) value))

;;; Defining classes

(defmacro define-gtk-class (name superclasses properties &optional options)
  "Define the Lisp class NAME for a GTK class, with accessors for its PROPERTIES.

Each property is (lisp-name :property \"gtk-name\" :type type ...), with :getter,
:getter-type, :enum, :object-type, :read-only, :write-only and :construct-only as
written by the generator. OPTIONS is (:gtk-type \"GtkLabel\" :get-type
\"gtk_label_get_type\" [:abstract t])."
  (destructuring-bind (&key gtk-type get-type abstract) options
    (let* ((specs (mapcar (lambda (p) (apply #'make-property-spec p)) properties))
           (writable (remove-if #'property-spec-read-only specs))
           (initarg-vars (mapcar (lambda (s) (declare (ignore s)) (gensym "INITARG")) writable)))
      `(progn
         (setf (gethash ',name *class-infos*)
               (make-class-info :name ',name :gtk-type ,gtk-type :get-type ,get-type :abstract ,abstract
                                :parent ',(first superclasses)
                                :properties (mapcar (lambda (p) (apply #'make-property-spec p)) ',properties)))
         (defclass ,name ,superclasses () ,@(when gtk-type `((:documentation ,(format nil "The GTK class ~a." gtk-type)))))
         (defmethod gtk-class-info ((object ,name)) (find-class-info ',name))
         ;; Declare the property initargs valid; CREATE-GTK-OBJECT does the work
         (defmethod initialize-instance :before
             ((object ,name) &key ,@(loop for s in writable for v in initarg-vars
                                          collect `((,(intern (symbol-name (property-spec-lisp-name s)) :keyword) ,v))))
           (declare (ignore ,@initarg-vars)))
         ,@(loop for s in specs
                 for accessor = (property-spec-lisp-name s)
                 unless (property-spec-write-only s)
                   collect `(defmethod ,accessor ((object ,name))
                              (read-property object (find-property-spec ',name ',accessor)))
                 unless (property-spec-read-only s)
                   collect `(defmethod (setf ,accessor) (value (object ,name))
                              (write-property object (find-property-spec ',name ',accessor) value)))
         (export '(,name ,@(mapcar #'property-spec-lisp-name specs)))
         ',name))))
