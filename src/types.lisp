;;;; Types: turning Lisp values into command text and replies into Lisp values.
;;;;
;;;; Every argument and result has a declared type, one of:
;;;;   :void     results only: no value
;;;;   :int      integer, also used for enums and flags
;;;;   :long     64-bit integer
;;;;   :bool     generalized boolean, sent as 1 or 0
;;;;   :double   real number
;;;;   :float    real number, passed as a C float
;;;;   :string   string. As an argument, NIL is passed as a NULL pointer. As a result, a NULL
;;;;             string comes back as "": GTK-server sends both the same way.
;;;;   :widget   GTK object: a handle (integer), an object with a handle, or NIL for NULL
;;;;   :pointer  any other pointer, same values as :widget
;;;;   :null     arguments only: always NULL, takes no Lisp value
;;;;
;;;; GTK-server prints :double and :float results with six decimals, so 1d-7 comes back
;;;; as 0.0 and 0.1234567 as 0.123457.

(in-package #:cl-ez-gtk-server)

(defparameter +argument-types+
  '((:int . "INT") (:long . "LONG") (:bool . "BOOL") (:double . "DOUBLE") (:float . "FLOAT")
    (:string . "STRING") (:widget . "WIDGET") (:pointer . "POINTER") (:null . "NULL")
    ;; Output arguments: GTK-server passes a pointer to its own variable and appends the
    ;; value to the reply. Used for g_object_get.
    (:ptr-int . "PTR_INT") (:ptr-long . "PTR_LONG") (:ptr-double . "PTR_DOUBLE") (:ptr-bool . "PTR_BOOL"))
  "Argument types and their GTK-server names.")

(defun fixed-argument-p (type)
  "True for argument types that take no Lisp value: :NULL and the output arguments."
  (member type '(:null :ptr-int :ptr-long :ptr-double :ptr-bool)))

(defparameter +result-types+
  '((:void . "NONE") (:int . "INT") (:long . "LONG") (:bool . "BOOL") (:double . "DOUBLE")
    (:float . "FLOAT") (:string . "STRING") (:widget . "WIDGET") (:pointer . "POINTER"))
  "Result types and their GTK-server names.")

(defun gtk-server-type (type kind)
  "The GTK-server name of TYPE. KIND is :ARGUMENT or :RESULT."
  (or (cdr (assoc type (if (eq kind :argument) +argument-types+ +result-types+)))
      (error "~s is not a valid ~(~a~) type. Valid are: ~{~s~^ ~}"
             type kind (mapcar #'car (if (eq kind :argument) +argument-types+ +result-types+)))))

;;; Handles

(defgeneric object-handle (object)
  (:documentation "The GTK-server handle (an integer) of OBJECT, for :WIDGET and :POINTER arguments.")
  (:method ((object integer)) object))

;;; Arguments

(defun write-quoted-string (string out)
  "Write STRING to OUT in double quotes, escaped the way GTK-server's parser expects."
  (write-char #\" out)
  (loop for c across string
        do (case c
             (#\\ (write-string "\\\\" out))
             (#\" (write-string "\\\"" out))
             (#\Newline (write-string "\\n" out))
             (#\Tab (write-string "\\t" out))
             (#\Return (write-string "\\r" out))
             (t (write-char c out))))
  (write-char #\" out))

(defun quote-string (string)
  "STRING in double quotes, escaped the way GTK-server's parser expects."
  (with-output-to-string (out) (write-quoted-string string out)))

(defun write-integer (n out)
  "Write the integer N to OUT in decimal, whatever the printer variables are."
  (write n :stream out :base 10 :radix nil))

(defun format-real (x)
  "X as decimal text without an exponent marker, which GTK-server's strtod understands."
  (let ((d (coerce x 'double-float)))
    ;; Rejects infinities and NaN; the largest finite double is fine (GTK uses it as "unlimited")
    (unless (<= (abs d) most-positive-double-float)
      (error "Cannot pass ~s to GTK-server" x))
    (format nil "~F" d)))

(defun write-argument (value type out)
  "Write the command text for VALUE as an argument of TYPE to OUT."
  (ecase type
    ((:int :long)
     (check-type value integer)
     (write-integer value out))
    (:bool (write-char (if value #\1 #\0) out))
    ((:double :float)
     (check-type value real)
     (write-string (format-real value) out))
    (:string
     ;; NIL is passed as NULL through the argument's actual type, see ACTUAL-ARGUMENT-TYPE
     (check-type value string)
     (write-quoted-string value out))
    ((:widget :pointer)
     (if (null value) (write-char #\0 out) (write-integer (object-handle value) out)))
    (:null (write-string "NULL" out))
    ((:ptr-int :ptr-long :ptr-double :ptr-bool) (write-char #\0 out))))

(defun encode-argument (value type)
  "The command text for VALUE as an argument of TYPE."
  (with-output-to-string (out) (write-argument value type out)))

(defun actual-argument-type (value type)
  "The type a call actually uses for VALUE: a NIL string becomes :NULL, because GTK-server
passes the text NULL in a STRING argument literally."
  (if (and (eq type :string) (null value)) :null type))

;;; Results

(defun unescape-string (reply command)
  "The string in REPLY, which GTK-server sends in double quotes with C escapes."
  (let ((end (1- (length reply))))
    (unless (and (plusp end) (char= (char reply 0) #\") (char= (char reply end) #\"))
      (error 'gtk-server-protocol-error :command command :reply reply :expected "a quoted string"))
    (with-output-to-string (out)
      (loop with i = 1
            while (< i end)
            do (let ((c (char reply i)))
                 (if (and (char= c #\\) (< (1+ i) end))
                     (let ((e (char reply (1+ i))))
                       (case e
                         (#\n (write-char #\Newline out) (incf i 2))
                         (#\t (write-char #\Tab out) (incf i 2))
                         (#\r (write-char #\Return out) (incf i 2))
                         (#\a (write-char (code-char 7) out) (incf i 2))
                         (#\x (write-char (code-char (parse-integer reply :start (+ i 2) :end (+ i 4) :radix 16)) out)
                          (incf i 4))
                         (t (write-char e out) (incf i 2))))
                     (progn (write-char c out) (incf i))))))))

(defun parse-number-reply (reply command)
  (let ((value (let ((*read-default-float-format* 'double-float)
                     (*read-eval* nil))
                 (ignore-errors (read-from-string reply)))))
    (unless (realp value)
      (error 'gtk-server-protocol-error :command command :reply reply :expected "a number"))
    value))

(defun parse-integer-reply (reply command)
  (or (ignore-errors (parse-integer reply))
      (error 'gtk-server-protocol-error :command command :reply reply :expected "an integer")))

(defun decode-result (reply type command)
  "The Lisp value of REPLY, the result of COMMAND declared as TYPE."
  (ecase type
    (:void nil)
    ((:int :long) (parse-integer-reply reply command))
    (:bool (/= 0 (parse-integer-reply reply command)))
    ((:double :float) (coerce (parse-number-reply reply command) 'double-float))
    ;; With C string escaping on, GTK-server quotes every string result, also a NULL
    ;; one, which comes back as "". Without escaping, both would be an empty line.
    (:string (if (string= reply "") "" (unescape-string reply command)))
    ((:widget :pointer) (let ((h (parse-integer-reply reply command))) (if (zerop h) nil h)))))
