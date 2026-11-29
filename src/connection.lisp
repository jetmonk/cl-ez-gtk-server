;;;; Layer 1: the connection to a GTK-server process.
;;;;
;;;; GTK-server runs as a separate process, started with -stdin. Every command is one
;;;; line, every reply is one line. All commands go through CALL-GTK, which holds the
;;;; connection's lock while it sends a command and reads its reply, so several Lisp
;;;; threads can use the connection.

(in-package #:cl-ez-gtk-server)

(defvar *gtk-server-program* "gtk-server-gtk4"
  "The GTK-server program: a name to find on the PATH, or a full path.")

(defvar *connection* nil
  "The current connection, used by CALL-GTK and all functions built on it.")

(defvar *debug* nil
  "When true, print every command and reply on *TRACE-OUTPUT*.")

(defvar *running-connections* '()
  "Connections not stopped yet, so they can be stopped when Lisp exits.")

(defvar *running-connections-lock* (bt:make-lock "running gtk-server connections"))

(defun stop-all-gtk-servers ()
  "Stop every running GTK-server. Called when Lisp exits, so that GTK-server ends cleanly
and the temporary files are removed."
  (dolist (c (bt:with-lock-held (*running-connections-lock*) (copy-list *running-connections*)))
    (ignore-errors (stop-gtk-server c))))

;; Each implementation has its own exit hook; UIOP does not offer a portable one
#+sbcl (pushnew 'stop-all-gtk-servers sb-ext:*exit-hooks*)
#+ccl (pushnew 'stop-all-gtk-servers ccl:*lisp-cleanup-functions*)
#+ecl (pushnew 'stop-all-gtk-servers si:*exit-hooks*)

(defclass connection ()
  ((process :initarg :process :reader connection-process)
   (to-server :initarg :to-server :reader connection-to-server)
   (from-server :initarg :from-server :reader connection-from-server)
   (lock :initform (bt:make-recursive-lock "gtk-server connection") :reader connection-lock)
   (alive :initform t :accessor connection-alive-p)
   (look :initform :gtk :accessor connection-look
         :documentation ":MACOS or :GTK, see START-GTK-SERVER.")
   (toolkit :initform nil :accessor connection-toolkit
            :documentation "What GTK-server reports with gtk_server_toolkit, e.g. \"GTK4\".")
   (definitions :initform (make-hash-table :test 'equal) :reader connection-definitions
                :documentation "C function name -> the definition GTK-server currently has for it.")
   (objects :initform (make-hash-table) :reader connection-objects
            :documentation "Handle -> the Lisp instance for that GTK object.")
   (gtypes :initform (make-hash-table :test 'equal) :reader connection-gtypes
           :documentation "GTK type name -> its GType in this GTK-server process.")
   (event-keys :initform (make-hash-table :test 'equal) :reader connection-event-keys
               :documentation "Text GTK-server reports for an event -> (object generic-function data).")
   (loop-tasks :initform '() :accessor connection-loop-tasks
               :documentation "Functions PROCESS-EVENTS calls after dispatching, like animations.")
   (event-queue :initform '() :accessor connection-event-queue
                :documentation "Events pumped but not dispatched yet, oldest first.")
   (event-thread :initform nil :accessor connection-event-thread)
   (event-loop-running :initform nil :accessor connection-event-loop-running)
   (last-command :initform nil :accessor connection-last-command)
   (batch :initform '() :accessor connection-batch
          :documentation "Commands queued by WITH-BATCH and not sent yet, newest first.")
   (unsynchronized :initform nil :accessor connection-unsynchronized
                   :documentation "NIL, or why replies may not match commands anymore: a call was
abandoned (by an interrupt or an error) after sending its command (:REPLY-OWED), or
possibly while sending it (:WRITE-INTERRUPTED). The next call resynchronizes first.")
   (error-file :initarg :error-file :reader connection-error-file
               :documentation "File receiving GTK-server's error output.")
   (config-file :initarg :config-file :reader connection-config-file
                :documentation "The empty configuration file GTK-server is started with.")))

(defmethod print-object ((c connection) stream)
  (print-unreadable-object (c stream :type t :identity t)
    (format stream "~:[stopped~;~:*~a~]" (and (connection-alive-p c) (connection-toolkit c)))))

;;; Temporary files

(defun temporary-file (name)
  "A new, unique pathname in the temporary directory."
  (merge-pathnames (format nil "ezgtk-~a-~36r~36r.tmp" name (get-universal-time) (random (expt 36 6)))
                   (uiop:temporary-directory)))

(defun read-file-or-nil (file)
  (when (and file (probe-file file))
    (string-right-trim '(#\Newline #\Space) (uiop:read-file-string file))))

;;; Starting and stopping

(defun start-gtk-server (&key (program *gtk-server-program*) log-file (make-current t) (event-loop t)
                           (default-css t) full-screen (look (if (uiop:os-macosx-p) :macos :gtk)))
  "Start GTK-server and return the connection. When MAKE-CURRENT is true (the default),
it also becomes *CONNECTION*. When EVENT-LOOP is true (the default), the event loop
thread starts too, so windows are drawn and handlers run; without it, call
PROCESS-EVENTS or RUN. When DEFAULT-CSS is true (the default), the toolkit's style
sheet *DEFAULT-CSS* is loaded. LOG-FILE, if given, makes GTK-server log every command it
receives there. On macOS, the green button of a window zooms it, unless FULL-SCREEN is
true: GTK cannot take a window out of full screen again there.

LOOK is :MACOS (the default on macOS) or :GTK (elsewhere). :MACOS uses macOS's system
font at its size, follows the system's light or dark appearance, puts macOS's own window
buttons in header bars, and loads *MACOS-CSS*, which gives controls macOS's colours and
shapes. :GTK is GTK's own theme, Adwaita."
  ;; GTK-server reads a gtk-server.cfg from the current directory, the home directory or
  ;; /usr/local/etc if there is one. Its constants would silently replace matching string
  ;; and integer arguments, so start it with an empty configuration of our own.
  (let* ((config-file (temporary-file "config"))
         (error-file (temporary-file "stderr"))
         (arguments (append (list "-stdin" (format nil "-cfg=~a" (uiop:native-namestring config-file)))
                            (when log-file (list (format nil "-log=~a" (uiop:native-namestring log-file))))))
         process)
    (with-open-file (s config-file :direction :output :if-exists :supersede)
      (format s "# Empty configuration: cl-ez-gtk-server defines every function itself.~%"))
    (setf process (uiop:launch-program (cons program arguments)
                                       :input :stream :output :stream
                                       :error-output error-file
                                       :external-format :utf-8))
    (let ((connection (make-instance 'connection
                                     :process process
                                     :to-server (uiop:process-info-input process)
                                     :from-server (uiop:process-info-output process)
                                     :error-file error-file
                                     :config-file config-file)))
      (bt:with-lock-held (*running-connections-lock*) (push connection *running-connections*))
      (when make-current (setf *connection* connection))
      ;; Strings in replies come back quoted and escaped, so a newline cannot end a reply early
      (expect-ok (call-gtk "gtk_server_enable_c_string_escaping" connection) "gtk_server_enable_c_string_escaping")
      (setf (connection-toolkit connection) (call-gtk "gtk_server_toolkit" connection))
      (when default-css
        (let ((*connection* connection)) (load-css *default-css*)))
      ;; Does nothing on other systems
      (call-gtk (format nil "gtk_server_macos_full_screen ~:[0~;1~]" full-screen) connection)
      (let ((*connection* connection)) (apply-look look connection))
      (when event-loop (start-event-loop connection))
      connection)))

(defun stop-gtk-server (&optional (connection *connection*))
  "Ask GTK-server to exit and clean up. Does nothing if it already stopped."
  (when connection
    ;; First the event loop, so it does not talk to a GTK-server that is exiting
    (stop-event-loop connection)
    (bt:with-recursive-lock-held ((connection-lock connection))
      (when (connection-alive-p connection)
        (ignore-errors
         (write-line "gtk_server_exit" (connection-to-server connection))
         (finish-output (connection-to-server connection))
         (read-line (connection-from-server connection) nil nil))
        (setf (connection-alive-p connection) nil))
      (finish-connection connection))
    (when (eq connection *connection*)
      (setf *connection* nil)))
  nil)

(defun finish-connection (connection)
  "Close the streams, wait for the process and remove the temporary files."
  (bt:with-lock-held (*running-connections-lock*)
    (setf *running-connections* (remove connection *running-connections*)))
  (let ((process (connection-process connection)))
    (ignore-errors (close (connection-to-server connection)))
    (ignore-errors (close (connection-from-server connection)))
    (prog1 (ignore-errors (uiop:wait-process process))
      (ignore-errors (delete-file (connection-config-file connection)))
      (ignore-errors (delete-file (connection-error-file connection))))))

(defmacro with-gtk-server ((&rest options &key program log-file event-loop default-css full-screen look) &body body)
  "Run BODY with a new GTK-server as *CONNECTION*, and stop it afterwards. OPTIONS are
those of START-GTK-SERVER."
  (declare (ignore program log-file event-loop default-css full-screen look))
  (let ((c (gensym "CONNECTION")))
    `(let* ((,c (start-gtk-server ,@options :make-current nil))
            (*connection* ,c))
       (unwind-protect (progn ,@body)
         (stop-gtk-server ,c)))))

(defmacro with-gui ((&optional (connection '*connection*)) &body body)
  "Run BODY holding the connection's lock, so that its calls are not interleaved with
calls from other threads."
  `(bt:with-recursive-lock-held ((connection-lock (or ,connection (error 'no-gtk-server))))
     ,@body))

;;; Commands

(defun connection-died (connection)
  "Mark CONNECTION as stopped and signal GTK-SERVER-DIED."
  (setf (connection-alive-p connection) nil)
  ;; Read the error output before FINISH-CONNECTION removes the file
  (let ((error-output (read-file-or-nil (connection-error-file connection)))
        (exit-code (finish-connection connection)))
    (error 'gtk-server-died
           :command (connection-last-command connection)
           :exit-code exit-code
           :error-output error-output)))

(defun send-line (line connection)
  (handler-case
      (let ((stream (connection-to-server connection)))
        (write-line line stream)
        (finish-output stream))
    (stream-error () (connection-died connection))))

(defun receive-line (connection)
  (or (handler-case (read-line (connection-from-server connection) nil nil)
        (stream-error () nil))
      (connection-died connection)))

(defmacro with-call-tracking ((connection) &body body)
  "Run BODY, which sends one command and reads its reply, calling (SENT) between the two.
If BODY is left early, by an interrupt like Ctrl-C at the REPL or by an error, mark the
connection unsynchronized, because a reply may be left unread."
  (let ((state (gensym "STATE")) (c (gensym "CONNECTION")))
    `(let ((,c ,connection)
           (,state :write-interrupted))
       (unwind-protect
            (flet ((sent () (setf ,state :reply-owed)))
              (multiple-value-prog1 (progn ,@body)
                (setf ,state nil)))
         (when (and ,state (connection-alive-p ,c))
           ;; Keep the more serious state if there is one already
           (unless (eq (connection-unsynchronized ,c) :write-interrupted)
             (setf (connection-unsynchronized ,c) ,state)))))))

(defun resynchronize (connection)
  "Make replies match commands again after an abandoned call: end a command that may have
been sent only partly, then send an echo with a new token and skip every reply up to it."
  (let ((token (format nil "ezgtk-sync-~36r" (random (expt 36 10)))))
    (with-call-tracking (connection)
      (when (eq (connection-unsynchronized connection) :write-interrupted)
        ;; A half-written command, or an empty line, gets the reply -1 and is otherwise ignored
        (send-line "" connection))
      (send-line (format nil "gtk_server_echo ~a" token) connection)
      (sent)
      (loop for reply = (receive-line connection)
            until (string= reply token)
            do (when *debug* (format *trace-output* "~&gtk< ~a  (skipped)~%" reply))))
    (setf (connection-unsynchronized connection) nil)))

(defun call-gtk (command &optional (connection *connection*))
  "Send COMMAND, a complete command line, to GTK-server and return its reply as a string."
  (unless connection
    (error 'no-gtk-server))
  (when (find #\Newline command)
    (error "A GTK-server command cannot contain a newline: ~s" command))
  (bt:with-recursive-lock-held ((connection-lock connection))
    (unless (connection-alive-p connection)
      (error 'gtk-server-died :command (connection-last-command connection)))
    (when (connection-unsynchronized connection)
      (resynchronize connection))
    (setf (connection-last-command connection) command)
    (when *debug* (format *trace-output* "~&gtk> ~a~%" command))
    (if (connection-batch connection)
        ;; Queued commands go first, so this call sees their effects; all in one go
        (send-batch connection command)
        (with-call-tracking (connection)
          (send-line command connection)
          (sent)
          (let ((reply (receive-line connection)))
            (when *debug* (format *trace-output* "~&gtk< ~a~%" reply))
            reply)))))

;;; Batches: sending many commands before reading their replies

(defvar *batching* '()
  "The connections for which the current thread is inside WITH-BATCH.")

(defparameter *batch-chunk-bytes* 4096
  "The most command text WITH-BATCH sends before reading the replies. While a chunk is
being written, GTK-server may be writing replies that nobody reads yet; a chunk that fits
in the pipe to GTK-server cannot block, so the two processes can never wait for each
other. Pipes hold at least 4 KB on Linux and 16 KB on macOS.")

(defmacro with-batch ((&optional (connection '*connection*)) &body body)
  "Run BODY with the calls that return nothing (setting properties, adding children,
connecting signals) queued and sent together when BODY ends, several times faster than
one at a time. A call that returns a value sends the queue first, so it sees the effect
of the queued calls. Holds the connection's lock like WITH-GUI.

Errors in queued commands appear when the queue is sent, naming the command: a wrong
reply signals GTK-SERVER-PROTOCOL-ERROR, GTK-server stopping signals GTK-SERVER-DIED.
Commands are sent in chunks (*BATCH-CHUNK-BYTES*), so the commands after the failed one
in its chunk have run already; later chunks are not sent."
  `(call-with-batch (or ,connection (error 'no-gtk-server)) (lambda () ,@body)))

(defun call-with-batch (connection function)
  (if (member connection *batching*)
      (funcall function)
      (bt:with-recursive-lock-held ((connection-lock connection))
        (let ((*batching* (cons connection *batching*)))
          (unwind-protect (funcall function)
            ;; Also after an error in BODY: the queued calls were made, so they take effect
            (when (and (connection-batch connection) (connection-alive-p connection))
              (send-batch connection)))))))

(defun batching-p (connection)
  (member connection *batching*))

(defun call-gtk-expecting-ok (command &optional (connection *connection*))
  "Send COMMAND, whose reply must be ok. Inside WITH-BATCH it is queued instead."
  (if (batching-p connection)
      (progn
        (when *debug* (format *trace-output* "~&gtk> ~a  (queued)~%" command))
        (push command (connection-batch connection))
        nil)
      (expect-ok (call-gtk command connection) command)))

(defun next-chunk (commands)
  "The first chunk of COMMANDS and the rest, as two values. A chunk holds commands up to
*BATCH-CHUNK-BYTES*, and a longer command is a chunk on its own."
  (let ((chunk '()) (bytes 0))
    (loop
      (when (null commands) (return))
      (let ((size (1+ (length (first commands)))))
        (when (and chunk (> (+ bytes size) *batch-chunk-bytes*)) (return))
        (push (pop commands) chunk)
        (incf bytes size)
        (when (> bytes *batch-chunk-bytes*) (return))))
    (values (nreverse chunk) commands)))

(defun send-batch (connection &optional final)
  "Send the queued commands chunk by chunk, reading each chunk's replies before sending
the next. FINAL, a command whose reply is wanted, goes after them, and its reply is
returned; so a call that needs a value costs no extra round trip in a batch."
  (let ((commands (append (reverse (connection-batch connection)) (and final (list final))))
        (stream (connection-to-server connection))
        (result nil))
    (setf (connection-batch connection) '())
    (loop while commands
          do (multiple-value-bind (chunk rest) (next-chunk commands)
               (setf commands rest)
               (with-call-tracking (connection)
                 (handler-case (progn (dolist (command chunk) (write-line command stream))
                                      (finish-output stream))
                   (stream-error () (connection-died connection)))
                 (sent)
                 (loop for (command . more) on chunk
                       do (setf (connection-last-command connection) command)
                          (let ((reply (receive-line connection)))
                            (when *debug* (format *trace-output* "~&gtk< ~a  (~a)~%" reply command))
                            (if (and final (null more) (null commands))
                                (setf result reply)
                                (expect-ok reply command)))))))
    result))

(defun expect-ok (reply command)
  (unless (string= reply "ok")
    (error 'gtk-server-protocol-error :command command :reply reply :expected "ok"))
  reply)

(defun raw-gtk (name &rest arguments)
  "Send the command NAME with ARGUMENTS and return the reply as a string. Strings are
quoted, integers and reals are sent as numbers, T and NIL as 1 and 0, objects as
their handle. For anything that needs exact types, use DEFINE-GTK-FUNCTION."
  (call-gtk (format nil "~a~{ ~a~}" name
                    (mapcar (lambda (a)
                              (etypecase a
                                (string (quote-string a))
                                (integer (format nil "~D" a))
                                (real (format-real a))
                                (symbol (if a "1" "0"))
                                (standard-object (format nil "~D" (object-handle a)))))
                            arguments))))
