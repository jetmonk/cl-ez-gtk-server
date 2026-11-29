;;;; The GIR generator: writes the toolkit's class and enum definitions from GTK's
;;;; GObject Introspection data (Gtk-4.0.gir).
;;;;
;;;; A development tool: run it when the class list or the GTK version changes, and
;;;; commit the result. Users of the toolkit never load it.
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server/generator")
;;;;   (cl-ez-gtk-server/generator:generate)
;;;;
;;;; For every property of the classes in *CLASSES* (and their ancestors and interfaces)
;;;; it records the GTK-server type, the getter function, and whether the property can
;;;; be written. Properties of types GTK-server cannot pass (records such as GdkRGBA,
;;;; arrays, GVariant) are listed in a comment instead.

(defpackage #:cl-ez-gtk-server/generator
  (:use #:cl)
  (:export #:generate #:*gir-directory* #:*classes*))

(in-package #:cl-ez-gtk-server/generator)

(defvar *gir-directory*
  (or (uiop:getenv "EZGTK_GIR_DIRECTORY")
      (find-if #'uiop:directory-exists-p '("/opt/local/share/gir-1.0/" "/opt/homebrew/share/gir-1.0/"
                                           "/usr/local/share/gir-1.0/" "/usr/share/gir-1.0/")))
  "Where the .gir files are.")

(defparameter *classes*
  '((widget "Widget") (window "Window") (box "Box") (grid "Grid") (label "Label")
    (button "Button") (toggle-button "ToggleButton") (check "CheckButton") (switch "Switch")
    (entry "Entry") (text-view "TextView") (scale "Scale") (spin "SpinButton")
    (drop-down "DropDown") (progress "ProgressBar") (picture "Picture")
    (scrolled "ScrolledWindow") (frame "Frame") (separator "Separator") (list-view "ListView")
    (list-box "ListBox") (column-view "ColumnView") (menu-bar "PopoverMenuBar") (menu-button "MenuButton")
    (notebook "Notebook") (paned "Paned") (expander "Expander") (header-bar "HeaderBar")
    (calendar "Calendar") (image "Image") (spinner "Spinner") (link-button "LinkButton")
    (search-entry "SearchEntry") (password-entry "PasswordEntry") (level-bar "LevelBar"))
  "The toolkit's classes: Lisp name and GTK class name. Ancestors are added automatically.")

(defparameter *root-class* 'gtk-object
  "The Lisp class for GObject, defined by the toolkit itself.")

;;; Reading GIR files

(defun child-nodes (node &optional name)
  (remove-if-not (lambda (c) (and (xmls:node-p c) (or (null name) (equal (xmls:node-name c) name))))
                 (xmls:node-children node)))

(defun attr (node name &optional ns)
  "The value of NODE's attribute NAME, in namespace NS (like \"c\" or \"glib\") or none."
  (loop for (n value . rest) in (xmls:node-attrs node)
        when (and (equal n name) (equal (getf rest :attr-ns) ns))
          return value))

(defun flag (node name)
  (equal (attr node name) "1"))

(defvar *types* (make-hash-table :test 'equal)
  "\"Namespace.Name\" -> (kind . node), for every type in the loaded GIR files.")

(defvar *loaded* '() "Namespaces loaded so far, as \"Name-Version\".")

(defun load-gir (name version)
  "Load NAME-VERSION.gir and everything it includes into *TYPES*."
  (let ((id (format nil "~a-~a" name version)))
    (unless (member id *loaded* :test #'equal)
      (push id *loaded*)
      (let* ((file (merge-pathnames (format nil "~a.gir" id) *gir-directory*))
             (root (with-open-file (s file :external-format :utf-8) (xmls:parse s))))
        ;; <include name= version=> names another GIR file; <c:include name=> is a C header
        (dolist (include (remove-if-not (lambda (i) (attr i "version")) (child-nodes root "include")))
          (let ((file (merge-pathnames (format nil "~a-~a.gir" (attr include "name") (attr include "version"))
                                       *gir-directory*)))
            (if (probe-file file)
                (load-gir (attr include "name") (attr include "version"))
                (warn "Included ~a not found, its types count as unsupported" file))))
        (dolist (namespace (child-nodes root "namespace"))
          (let ((ns (attr namespace "name")))
            (dolist (node (child-nodes namespace))
              (let ((kind (xmls:node-name node))
                    (type-name (attr node "name")))
                (when (and type-name (member kind '("class" "interface" "enumeration" "bitfield" "record" "union"
                                                    "alias" "callback")
                                             :test #'equal))
                  (setf (gethash (format nil "~a.~a" ns type-name) *types*) (cons kind node)))))))))))

(defun qualify (name namespace)
  (if (find #\. name) name (format nil "~a.~a" namespace name)))

(defun find-type (name namespace)
  (gethash (qualify name namespace) *types*))

;;; Property types

(defparameter +basic-types+
  '(("gboolean" . :bool)
    ("gint" . :int) ("guint" . :int) ("gint8" . :int) ("guint8" . :int) ("gchar" . :int) ("guchar" . :int)
    ("gint16" . :int) ("guint16" . :int) ("gint32" . :int) ("guint32" . :int) ("gunichar" . :int)
    ("gint64" . :long) ("guint64" . :long) ("glong" . :long) ("gulong" . :long)
    ("gsize" . :long) ("gssize" . :long) ("GType" . :long)
    ;; Floats in a variable argument list are passed as double, so g_object_set needs DOUBLE
    ("gfloat" . :double) ("gdouble" . :double)
    ("utf8" . :string) ("filename" . :string))
  "GIR basic types and the toolkit's types.")

(defun classify-type (type-node namespace)
  "The toolkit type of a property's <type>: (values type detail), where detail is the
qualified enum name for enums and flags, or the GTK type name for objects. Returns NIL
and a reason for types GTK-server cannot pass."
  (let* ((name (and type-node (attr type-node "name")))
         (basic (and name (cdr (assoc name +basic-types+ :test #'equal)))))
    (cond ((null type-node) (values nil "no simple type (array or list)"))
          (basic (values basic nil))
          (t (let ((entry (find-type name namespace)))
               (if (null entry)
                   (values nil (format nil "unknown type ~a" name))
                   (destructuring-bind (kind . node) entry
                     (cond ((member kind '("enumeration" "bitfield") :test #'equal)
                            (values :int (qualify name namespace)))
                           ((member kind '("class" "interface") :test #'equal)
                            (values :widget (or (attr node "type-name" "glib") (qualify name namespace))))
                           ((equal kind "alias")
                            (classify-type (first (child-nodes node "type")) namespace))
                           (t (values nil (format nil "~a ~a" kind (qualify name namespace))))))))))))

;;; Getters

(defun methods (node) (child-nodes node "method"))

(defun method-named (node name)
  (find name (methods node) :key (lambda (m) (attr m "name")) :test #'equal))

(defun find-getter (owner property)
  "The getter method of PROPERTY in OWNER (a class or interface node), or NIL. In order of
preference: a method marked glib:get-property, the property's getter attribute, then the
naming convention get_NAME or is_NAME."
  (let ((name (attr property "name"))
        (underscored (substitute #\_ #\- (attr property "name"))))
    (or (find-if (lambda (m) (equal (attr m "get-property" "glib") name)) (methods owner))
        (let ((g (attr property "getter"))) (and g (method-named owner g)))
        (method-named owner (format nil "get_~a" underscored))
        (method-named owner (format nil "is_~a" underscored)))))

(defun getter-result-type (method namespace)
  "The toolkit type of METHOD's result. Unlike a property value in g_object_set, which is
promoted to double, a C function returning float must be called as returning FLOAT."
  (let ((type (first (child-nodes (first (child-nodes method "return-value")) "type"))))
    (if (and type (equal (attr type "name") "gfloat"))
        :float
        (values (classify-type type namespace)))))

(defun getter-is-plain (method)
  "True if METHOD takes only the object itself (no other parameters), so it can be called
with just the handle."
  (let ((parameters (first (child-nodes method "parameters"))))
    (or (null parameters) (null (child-nodes parameters "parameter")))))

;;; Lisp names

(defun lisp-symbol (name)
  (intern (string-upcase name) '#:cl-ez-gtk-server/generator))

(defparameter *renamed-properties*
  '(("name" . "widget-name"))
  "GTK property names whose accessor gets another name: \"name\" is the toolkit's own
initarg for naming the parts of a window.")

(defun clashing-name-p (name)
  "True if NAME is an external symbol of COMMON-LISP, which may not be redefined, or of a
package CL-USER uses (like SBCL's SB-EXT, which exports OVERWRITE): exporting it from the
toolkit would make (use-package :ezgtk) fail in CL-USER."
  (some (lambda (package)
          (eq (nth-value 1 (find-symbol (string-upcase name) package)) :external))
        (adjoin (find-package '#:common-lisp) (package-use-list '#:cl-user))))

(defun property-lisp-name (class-name property-name)
  "The accessor name: the property name, renamed by *RENAMED-PROPERTIES*, or
CLASS-PROPERTY when the name clashes (see CLASHING-NAME-P)."
  (cond ((cdr (assoc property-name *renamed-properties* :test #'equal)))
        ((clashing-name-p property-name) (format nil "~(~a~)-~a" class-name property-name))
        (t property-name)))

(defun enum-lisp-name (qualified)
  "Gtk.Align -> align, Pango.EllipsizeMode -> pango-ellipsize-mode."
  (let* ((dot (position #\. qualified))
         (ns (subseq qualified 0 dot))
         (name (subseq qualified (1+ dot)))
         (words (with-output-to-string (out)
                  (loop for c across name for i from 0
                        do (when (and (plusp i) (upper-case-p c)) (write-char #\- out))
                           (write-char (char-downcase c) out)))))
    (if (equal ns "Gtk") words (format nil "~(~a~)-~a" ns words))))

;;; Collecting classes and properties

(defstruct prop name lisp-name type detail getter getter-type getter-frees writable readable construct-only skipped)

(defun class-node (gtk-name)
  (let ((entry (find-type gtk-name "Gtk")))
    (unless (and entry (equal (car entry) "class"))
      (error "No GTK class ~a" gtk-name))
    (cdr entry)))

(defun interfaces (class-node)
  (mapcar (lambda (i) (qualify (attr i "name") "Gtk")) (child-nodes class-node "implements")))

(defun all-interfaces (gtk-name)
  "Interfaces implemented by GTK-NAME or any of its ancestors."
  (loop for name = gtk-name then (attr node "parent")
        for node = (and name (cdr (find-type name "Gtk")))
        while (and node (equal (car (find-type name "Gtk")) "class"))
        append (interfaces node)))

(defun collect-properties (lisp-name owner-node namespace)
  (loop for p in (child-nodes owner-node "property")
        unless (flag p "deprecated")
          collect (multiple-value-bind (type detail) (classify-type (first (child-nodes p "type")) namespace)
                    (let* ((getter (find-getter owner-node p))
                           (getter (and getter (getter-is-plain getter) getter)))
                      (make-prop :name (attr p "name")
                                 :lisp-name (property-lisp-name lisp-name (attr p "name"))
                                 :type type :detail detail
                                 :getter (and getter (attr getter "identifier" "c"))
                                 :getter-type (and getter (getter-result-type getter namespace))
                                 :getter-frees (and getter
                                                    (equal (attr (first (child-nodes getter "return-value"))
                                                                 "transfer-ownership")
                                                           "full"))
                                 :writable (flag p "writable")
                                 :readable (not (equal (attr p "readable") "0"))
                                 :construct-only (flag p "construct-only")
                                 :skipped (and (null type) detail))))))

(defun class-properties (lisp-name gtk-name parent-gtk-name)
  "Properties of GTK-NAME itself, plus those of interfaces it implements that its parent
does not."
  (let* ((node (class-node gtk-name))
         (inherited (and parent-gtk-name (all-interfaces parent-gtk-name)))
         (own (collect-properties lisp-name node "Gtk")))
    (dolist (interface (interfaces node))
      (unless (member interface inherited :test #'equal)
        (let ((entry (find-type interface "Gtk")))
          (when entry
            (setf own (append own (collect-properties lisp-name (cdr entry)
                                                      (subseq interface 0 (position #\. interface)))))))))
    ;; A class may override an interface's property, like GtkListBase's orientation: keep
    ;; one, the one with a getter if either has one
    (let ((unique '()))
      (dolist (p own)
        (let ((same (find (prop-name p) unique :key #'prop-name :test #'equal)))
          (cond ((null same) (push p unique))
                ((and (prop-getter p) (not (prop-getter same)))
                 (setf unique (substitute p same unique))))))
      (sort unique #'string< :key #'prop-name))))

(defun class-list ()
  "*CLASSES* plus their ancestors below GObject, parents first, as (lisp-name gtk-name parent)."
  (let ((result '()))
    (labels ((lisp-name-of (gtk-name)
               (or (first (find gtk-name *classes* :key #'second :test #'equal))
                   (lisp-symbol (enum-lisp-name (qualify gtk-name "Gtk")))))
             (add (gtk-name)
               (unless (find gtk-name result :key #'second :test #'equal)
                 (let ((parent (attr (class-node gtk-name) "parent")))
                   (when (and parent (not (member parent '("GObject.InitiallyUnowned" "GObject.Object")
                                                  :test #'equal)))
                     (add parent))
                   (setf result (append result (list (list (lisp-name-of gtk-name) gtk-name
                                                           (and parent (not (find #\. parent)) parent)))))))))
      (dolist (c *classes*) (add (second c)))
      (mapcar (lambda (c) (list (first c) (second c)
                                (if (third c) (first (find (third c) result :key #'second :test #'equal)) *root-class*)
                                (third c)))
              result))))

;;; Writing

(defun enum-members (qualified)
  (let ((entry (gethash qualified *types*)))
    (loop for m in (child-nodes (cdr entry) "member")
          collect (cons (intern (string-upcase (substitute #\- #\_ (attr m "name"))) :keyword)
                        (parse-integer (attr m "value"))))))

(defun write-property (p out)
  (format out "~%   (~(~a~) :property ~s :type ~s" (prop-lisp-name p) (prop-name p) (prop-type p))
  (when (and (eq (prop-type p) :int) (prop-detail p))
    (format out " :enum ~(~a~)" (enum-lisp-name (prop-detail p))))
  (when (and (eq (prop-type p) :widget) (prop-detail p))
    (format out " :object-type ~s" (prop-detail p)))
  (when (prop-getter p) (format out " :getter ~s" (prop-getter p)))
  (when (and (prop-getter p) (prop-getter-type p) (not (eq (prop-getter-type p) (prop-type p))))
    (format out " :getter-type ~s" (prop-getter-type p)))
  (when (prop-getter-frees p) (format out " :getter-frees t"))
  (unless (prop-writable p) (format out " :read-only t"))
  (unless (prop-readable p) (format out " :write-only t"))
  (when (prop-construct-only p) (format out " :construct-only t"))
  (format out ")"))

(defun generate (&key (output (asdf:system-relative-pathname "cl-ez-gtk-server" "src/generated/gtk-classes.lisp"))
                   (gtk-version "4.0"))
  "Read the GIR files and write the class and enum definitions to OUTPUT."
  (clrhash *types*)
  (setf *loaded* '())
  (load-gir "Gtk" gtk-version)
  (let* ((classes (class-list))
         (all (loop for (lisp-name gtk-name parent-lisp parent-gtk) in classes
                    collect (list lisp-name gtk-name parent-lisp (class-properties lisp-name gtk-name parent-gtk))))
         (enums (sort (remove-duplicates
                       (loop for (nil nil nil props) in all
                             append (loop for p in props
                                          when (and (eq (prop-type p) :int) (prop-detail p)) collect (prop-detail p)))
                       :test #'equal)
                      #'string<))
         (count-props 0) (count-skipped 0) (count-no-getter 0))
    (ensure-directories-exist output)
    (with-open-file (out output :direction :output :if-exists :supersede :external-format :utf-8)
      (let ((*print-case* :downcase))
        (format out ";;;; GENERATED by cl-ez-gtk-server/generator from ~a.gir (GTK ~a). Do not edit.~%~
                     ;;;; Regenerate with (cl-ez-gtk-server/generator:generate).~%~%~
                     (in-package #:cl-ez-gtk-server)~%"
                (format nil "Gtk-~a" gtk-version) gtk-version)
        (format out "~%;;; Enumerations and flags used by the properties below~%")
        (dolist (e enums)
          (let ((node (cdr (gethash e *types*))))
            (format out "~%(define-gtk-enum ~(~a~) ~s ~s~%  ~(~s~))~%"
                    (enum-lisp-name e) (attr node "type" "c")
                    (if (equal (car (gethash e *types*)) "bitfield") :flags :enum)
                    (enum-members e))))
        (format out "~%;;; Classes~%")
        (loop for (lisp-name gtk-name parent props) in all
              for node = (class-node gtk-name)
              do (let ((supported (remove-if #'prop-skipped props))
                       (skipped (remove-if-not #'prop-skipped props)))
                   (incf count-props (length supported))
                   (incf count-skipped (length skipped))
                   (incf count-no-getter (count-if (lambda (p) (and (prop-readable p) (null (prop-getter p)))) supported))
                   (format out "~%(define-gtk-class ~(~a~) (~(~a~))~%  (" lisp-name parent)
                   (loop for p in supported for first = t then nil
                         do (if first
                                (let ((s (with-output-to-string (o) (write-property p o))))
                                  ;; the first property goes on the line of the opening parenthesis
                                  (write-string (string-left-trim '(#\Newline #\Space) s) out))
                                (write-property p out)))
                   (format out ")~%  (:gtk-type ~s :get-type ~s~:[~; :abstract t~]))~%"
                           (attr node "type" "c") (attr node "get-type" "glib") (flag node "abstract"))
                   (when skipped
                     (format out ";; Not supported: ~{~a~^, ~}~%"
                             (mapcar (lambda (p) (format nil "~a (~a)" (prop-name p) (prop-skipped p))) skipped)))))))
    (format t "~&Wrote ~a~%  ~d classes, ~d enums, ~d properties (~d readable without getter), ~d not supported~%"
            output (length all) (length enums) count-props count-no-getter count-skipped)
    output))
