;;;; Tests for the generated class definitions: every property's type and getter must
;;;; agree with GTK. The generated file is read as data, so this needs neither the
;;;; object model nor the generator itself.

(in-package #:cl-ez-gtk-server/tests)

(defun generated-forms ()
  "The forms of src/generated/gtk-classes.lisp, read as data."
  (let ((*package* (find-package '#:cl-ez-gtk-server)))
    (with-open-file (s (asdf:system-relative-pathname "cl-ez-gtk-server" "src/generated/gtk-classes.lisp")
                       :external-format :utf-8)
      (loop for form = (read s nil s) until (eq form s) collect form))))

(defun generated-enums (forms)
  "Enum name -> list of (keyword . value)."
  (loop for f in forms
        when (and (consp f) (string= (first f) "DEFINE-GTK-ENUM"))
          collect (cons (second f) (fifth f))))

(defun gtk-call (c-name result types &rest values)
  "Call the C function C-NAME with VALUES, declared with RESULT and argument TYPES."
  (ezgtk::call-gtk-function (ezgtk::make-gtk-function c-name result types "NONE" nil) values))

(defun object-set (object property type value)
  "g_object_set (object, property, value, NULL), with VALUE passed as TYPE."
  (ezgtk::call-gtk-function (ezgtk::make-gtk-function "g_object_set" :void (list :widget :string type :null) "NONE" 2)
                            (list object property value)))

(defun new-value (type enum-members current)
  "A value of TYPE different from CURRENT, which GTK accepts for most properties."
  (cond (enum-members (let ((other (find current enum-members :key #'cdr :test-not #'eql)))
                        (and other (cdr other))))
        ((eq type :string) (format nil "ezgtk ✓ ~a" (or current "")))
        ((eq type :bool) (not current))
        ((eq type :int) (if (eql current 1) 2 1))
        ((eq type :long) current)
        ((member type '(:double :float)) (if (< (abs (- current 0.5)) 0.01) 0.25d0 0.5d0))))

(defun same-value-p (type a b)
  (if (member type '(:double :float))
      ;; Some GTK properties store doubles with less precision, like opacity in 1/255 steps
      (and (realp a) (realp b) (< (abs (- a b)) 0.01))
      (equal a b)))

;;; Properties whose value GTK limits by design, so the value read back differs
(defparameter *limited-properties*
  '(("SpinButton" "value" "clamped to the adjustment, which is 0..0 by default")
    ("SpinButton" "text" "only numbers are accepted")
    ("SpinButton" "digits" "clamped, together with the climb rate")
    ("SpinButton" "climb-rate" "clamped by GTK")
    ("DropDown" "selected" "an index into the model, which is empty")
    ("Notebook" "page" "an index into the pages, of which there are none")
    ("Scale" "digits" "")
    ("Scale" "round-digits" ""))
  "(class property reason): skip the change-and-read-back check for these.")

(defun limited-p (gtk-type property)
  (find-if (lambda (e) (and (search (first e) gtk-type) (string= (second e) property))) *limited-properties*))

(deftest generated-properties
  (let* ((forms (generated-forms))
         (enums (generated-enums forms))
         (classes (remove-if-not (lambda (f) (and (consp f) (string= (first f) "DEFINE-GTK-CLASS"))) forms))
         (getters 0) (changes 0) (skipped 0))
    (check (> (length classes) 10) "the generated file has the classes")
    (with-gtk-server ()
      (dolist (class classes)
        (destructuring-bind (name parents slots (&key gtk-type get-type abstract)) (rest class)
          (declare (ignore parents))
          (unless abstract
            (let* ((gtype (gtk-call get-type :long '()))
                   (object (gtk-call "g_object_new" :widget '(:long :null) gtype)))
              (check (integerp object) (format nil "create ~a (~(~a~))" gtk-type name))
              (dolist (slot slots)
                (destructuring-bind (slot-name &key property type enum getter getter-type read-only write-only
                                               construct-only &allow-other-keys)
                    slot
                  (declare (ignore slot-name))
                  (when (and getter (not write-only))
                    (let* ((result-type (or getter-type type))
                           (members (and enum (cdr (assoc enum enums))))
                           (current (gtk-call getter result-type '(:widget) object)))
                      (incf getters)
                      (when (and (not read-only) (not construct-only) (not (eq type :widget)))
                        (if (limited-p gtk-type property)
                            (incf skipped)
                            (let ((value (new-value type members current)))
                              (when value
                                (incf changes)
                                (object-set object property type value)
                                (let ((read-back (gtk-call getter result-type '(:widget) object)))
                                  (check (same-value-p type read-back value)
                                         (format nil "~a ~a: set ~s, read back ~s"
                                                 gtk-type property value read-back)))
                                ;; Restore it, so it cannot affect properties tested later
                                ;; (max-length limits text, for example)
                                (object-set object property type current)))))))))
              (when (string= gtk-type "GtkWindow")
                (gtk-call "gtk_window_destroy" :void '(:widget) object))))))
      ;; GLib reports wrong property types and values on GTK-server's error output
      (let* ((errors (ezgtk::read-file-or-nil (ezgtk::connection-error-file *connection*)))
             (lines (and errors (uiop:split-string errors :separator '(#\Newline))))
             (warnings (remove-if-not (lambda (line) (or (search "CRITICAL" line) (search "WARNING" line))) lines)))
        (check (null warnings)
               (format nil "no GLib warnings or criticals~@[:~%    ~{~a~^~%    ~}~]"
                       (and warnings (subseq warnings 0 (min 10 (length warnings))))))))
    (format t "~&  ~d getters called, ~d properties changed and read back, ~d limited by GTK skipped~%"
            getters changes skipped)))
