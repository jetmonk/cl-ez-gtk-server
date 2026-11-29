;;;; Enumerations and flags: keywords in Lisp, integers in GTK.
;;;;
;;;; An enumeration property takes one keyword, like :center for GtkAlign. A flags
;;;; property takes a list of keywords, like (:spellcheck :lowercase), which are
;;;; combined. Integers are accepted too, for values the table does not know.

(in-package #:cl-ez-gtk-server)

(defstruct (gtk-enum (:constructor make-gtk-enum (name c-type kind members)))
  name
  (c-type "" :type string)
  (kind :enum)                  ; :enum or :flags
  (members '() :type list))     ; (keyword . value)

(defvar *enums* (make-hash-table) "Enum name -> GTK-ENUM.")

(defmacro define-gtk-enum (name c-type kind members)
  "Define the enumeration (KIND :ENUM) or flags (KIND :FLAGS) NAME, the C type C-TYPE,
with MEMBERS as a list of (keyword . value)."
  `(progn
     (setf (gethash ',name *enums*) (make-gtk-enum ',name ,c-type ,kind ',members))
     (export ',name)
     ',name))

(defun find-enum (name)
  (or (gethash name *enums*) (error "There is no enumeration ~s" name)))

(defun enum-keywords (name)
  "The keywords of the enumeration or flags NAME, like (:FILL :START :END ...)."
  (mapcar #'car (gtk-enum-members (find-enum name))))

(defun enum-value (name value)
  "The integer for VALUE in the enumeration or flags NAME. VALUE is a keyword, an integer,
or for flags a list of keywords and integers."
  (let ((enum (find-enum name)))
    (labels ((one (v)
               (etypecase v
                 (integer v)
                 (keyword (or (cdr (assoc v (gtk-enum-members enum)))
                              (error "~s is not a value of ~(~a~). Valid are: ~{~s~^ ~}"
                                     v name (enum-keywords name)))))))
      (if (and (eq (gtk-enum-kind enum) :flags) (listp value))
          (reduce #'logior (mapcar #'one value) :initial-value 0)
          (one value)))))

(defun enum-from-value (name integer)
  "The keyword for INTEGER in the enumeration NAME, or for flags the list of keywords whose
bits are set. Values the table does not know are returned as integers."
  (let ((enum (find-enum name)))
    (if (eq (gtk-enum-kind enum) :flags)
        (let ((keywords '()) (rest integer))
          (dolist (m (gtk-enum-members enum))
            (when (and (plusp (cdr m)) (= (logand integer (cdr m)) (cdr m))
                       (= (logcount (cdr m)) 1))
              (push (car m) keywords)
              (setf rest (logandc2 rest (cdr m)))))
          (let ((result (nreverse keywords)))
            (if (zerop rest) result (append result (list rest)))))
        (or (car (rassoc integer (gtk-enum-members enum))) integer))))
