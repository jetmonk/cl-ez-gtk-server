;;;; Defining GTK functions: DEFINE-GTK-FUNCTION.
;;;;
;;;; GTK-server only calls C functions it has a definition for. Instead of a
;;;; gtk-server.cfg file, every Lisp function sends its C function's definition the
;;;; first time it is used on a connection. The connection remembers which definition
;;;; GTK-server currently has for each C function, and sends a new one only when a
;;;; call needs a different one: when several Lisp functions use the same C function
;;;; with different argument types (g_object_set for each property type), or when a
;;;; string argument is NIL and must be passed as NULL.

(in-package #:cl-ez-gtk-server)

(defstruct (gtk-function (:constructor make-gtk-function (c-name result arguments signal variadic)))
  "What GTK-server needs to know about a C function."
  (c-name "" :type string)
  (result :void)
  (arguments '() :type list)         ; argument types, including :null ones
  (signal "NONE" :type string)       ; callback signal for objects this function creates
  (variadic nil)                     ; amount of fixed arguments, or NIL
  (definitions '()))                 ; cache: actual argument types -> definition command

(defun definition-command (function argument-types)
  "The gtk_server_define command for FUNCTION, called with ARGUMENT-TYPES."
  (let ((types (mapcar (lambda (type) (gtk-server-type type :argument)) argument-types))
        (result (gtk-server-type (gtk-function-result function) :result)))
    (if (gtk-function-variadic function)
        (format nil "gtk_server_define_variadic ~a ~a ~a ~d ~d~{ ~a~}"
                (gtk-function-c-name function) (gtk-function-signal function) result
                (length types) (gtk-function-variadic function) types)
        (format nil "gtk_server_define ~a ~a ~a ~d~{ ~a~}"
                (gtk-function-c-name function) (gtk-function-signal function) result
                (length types) types))))

(defun cached-definition-command (function argument-types)
  "DEFINITION-COMMAND, computed once per FUNCTION and ARGUMENT-TYPES. Usually there is only
one entry; a second one appears when a NIL string is passed as NULL. Two threads may both
compute a missing entry, which is harmless."
  (let ((entry (assoc argument-types (gtk-function-definitions function) :test #'equal)))
    (if entry
        (cdr entry)
        (let ((definition (definition-command function argument-types)))
          (push (cons argument-types definition) (gtk-function-definitions function))
          definition))))

(defun ensure-definition (function argument-types connection)
  "Make sure GTK-server has the definition of FUNCTION for ARGUMENT-TYPES."
  (let ((definition (cached-definition-command function argument-types))
        (known (connection-definitions connection)))
    (unless (equal (gethash (gtk-function-c-name function) known) definition)
      ;; Inside WITH-BATCH the definition is queued, ahead of the calls that need it
      (call-gtk-expecting-ok definition connection)
      (setf (gethash (gtk-function-c-name function) known) definition))))

(defun queueable-p (function)
  "True if a call of FUNCTION returns nothing, so WITH-BATCH can queue it: no result and
no output arguments."
  (and (eq (gtk-function-result function) :void)
       (notany (lambda (type) (and (fixed-argument-p type) (not (eq type :null))))
               (gtk-function-arguments function))))

(defun call-gtk-function (function values &optional (connection *connection*))
  "Call FUNCTION with VALUES, one for each argument that takes a value (not :NULL or an
output argument), and return its result as a Lisp value."
  (multiple-value-bind (reply command) (call-gtk-function-reply function values connection)
    (decode-result reply (gtk-function-result function) command)))

(defun call-gtk-function-reply (function values &optional (connection *connection*))
  "Like CALL-GTK-FUNCTION, but return GTK-server's reply as a string, and the command."
  (unless connection
    (error 'no-gtk-server))
  (let* ((actual '())
         (command
           ;; Built before taking the lock, so several threads can do this at the same time
           (with-output-to-string (out)
             (write-string (gtk-function-c-name function) out)
             ;; Pair the values with the non-:null argument types
             (dolist (type (gtk-function-arguments function))
               (write-char #\Space out)
               (if (fixed-argument-p type)
                   (progn (push type actual) (write-argument nil type out))
                   (let* ((value (if values
                                     (pop values)
                                     (error "Too few arguments for ~a" (gtk-function-c-name function))))
                          (type (actual-argument-type value type)))
                     (push type actual)
                     (write-argument value type out))))))
         (reply nil))
    (when values
      (error "Too many arguments for ~a" (gtk-function-c-name function)))
    (setf actual (nreverse actual))
    ;; Hold the lock across definition and call, so another thread cannot redefine in between
    (bt:with-recursive-lock-held ((connection-lock connection))
      (ensure-definition function actual connection)
      (setf reply (if (and (batching-p connection) (queueable-p function))
                      ;; Nothing to wait for: queue it (WITH-BATCH)
                      (progn (call-gtk-expecting-ok command connection) "ok")
                      (call-gtk command connection))))
    ;; Decoded by the caller, after the lock is released
    (values reply command)))

(defmacro define-gtk-function (lisp-name c-name result (&rest arguments) &key (signal "NONE") variadic documentation)
  "Define LISP-NAME as a Lisp function calling the C function C-NAME through GTK-server.

RESULT is the result type, ARGUMENTS the argument types in order: either a type, or
(name type) to name the Lisp parameter. :NULL arguments are always passed as NULL and
take no Lisp parameter. VARIADIC is the amount of fixed arguments of a C function with a
variable argument list. SIGNAL is the callback signal of objects the function creates.

  (define-gtk-function window-new \"gtk_window_new\" :widget ())
  (define-gtk-function window-set-title \"gtk_window_set_title\" :void
    ((window :widget) (title :string)))"
  (let* ((specs (mapcar (lambda (a) (if (consp a) a (list nil a))) arguments))
         (parameters (loop for (name type) in specs
                           for i from 1
                           unless (fixed-argument-p type)
                             collect (or name (intern (format nil "ARG~d" i)))))
         (types (mapcar #'second specs)))
    (dolist (type types) (gtk-server-type type :argument))
    (gtk-server-type result :result)
    `(defun ,lisp-name ,parameters
       ,@(when documentation (list documentation))
       (call-gtk-function (load-time-value (make-gtk-function ,c-name ,result ',types ,signal ,variadic))
                          (list ,@parameters)))))
