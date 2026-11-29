;;;; Tests for the connection layer. They start a real GTK-server (GTK4). Windows are
;;;; created but never shown.

(in-package #:cl-ez-gtk-server/tests)

(define-gtk-function window-new "gtk_window_new" :widget () :signal "close-request")
(define-gtk-function window-destroy "gtk_window_destroy" :void ((window :widget)))
(define-gtk-function window-set-title "gtk_window_set_title" :void ((window :widget) (title :string)))
(define-gtk-function window-get-title "gtk_window_get_title" :string ((window :widget)))
(define-gtk-function window-set-resizable "gtk_window_set_resizable" :void ((window :widget) (resizable :bool)))
(define-gtk-function window-get-resizable "gtk_window_get_resizable" :bool ((window :widget)))
(define-gtk-function widget-set-opacity "gtk_widget_set_opacity" :void ((widget :widget) (opacity :double)))
(define-gtk-function widget-get-opacity "gtk_widget_get_opacity" :double ((widget :widget)))
(define-gtk-function widget-set-margin-start "gtk_widget_set_margin_start" :void ((widget :widget) (margin :int)))
(define-gtk-function widget-get-margin-start "gtk_widget_get_margin_start" :int ((widget :widget)))
;; The same C function with two different argument types, and variadic
(define-gtk-function object-set-string "g_object_set" :void
  ((object :widget) (property :string) (value :string) :null) :variadic 2)
(define-gtk-function object-set-int "g_object_set" :void
  ((object :widget) (property :string) (value :int) :null) :variadic 2)
(define-gtk-function adjustment-new "gtk_adjustment_new" :widget
  ((value :double) (lower :double) (upper :double) (step :double) (page :double) (page-size :double)))
(define-gtk-function adjustment-set-value "gtk_adjustment_set_value" :void ((adjustment :widget) (value :double)))
(define-gtk-function adjustment-get-value "gtk_adjustment_get_value" :double ((adjustment :widget)))
(define-gtk-function adjustment-set-upper "gtk_adjustment_set_upper" :void ((adjustment :widget) (upper :double)))
(define-gtk-function adjustment-get-upper "gtk_adjustment_get_upper" :double ((adjustment :widget)))
(define-gtk-function object-unref "g_object_unref" :void ((object :widget)))
(define-gtk-function no-such-function "gtk_ezgtk_no_such_function" :void ())

(deftest start-and-stop
  (let ((c (start-gtk-server :make-current nil)))
    (check (connection-alive-p c) "connection is alive after start")
    (check (equal (connection-toolkit c) "GTK4") "toolkit is GTK4")
    (check (equal (call-gtk "gtk_server_version" c) "2.4.7") "gtk_server_version")
    (stop-gtk-server c)
    (check (not (connection-alive-p c)) "connection is stopped after stop")
    (check (null (stop-gtk-server c)) "stopping twice is harmless")))

(deftest strings
  (with-gtk-server ()
    (let ((w (window-new)))
      (check (integerp w) "gtk_window_new returns a handle")
      (check (equal (window-get-title w) "") "a NULL string result comes back as \"\"")
      (dolist (title (list "plain"
                           ""
                           "with spaces and 'single' and \"double\" quotes"
                           "back\\slash, a\\\\b, trailing\\"
                           (format nil "line one~%line two~Ctab~Creturn" #\Tab #\Return)
                           "unicode: ümlaut, ✓, 日本語, emoji 🎉"
                           "GTK_WINDOW_TOPLEVEL"))
        (window-set-title w title)
        (check (equal (window-get-title w) title) (format nil "title round trip: ~s" title)))
      (window-set-title w "something")
      (window-set-title w nil)
      (check (equal (window-get-title w) "") "a NIL string argument is passed as NULL and clears the title")
      (window-destroy w))))

(deftest numbers-and-booleans
  (with-gtk-server ()
    (let ((w (window-new)))
      (window-set-resizable w nil)
      (check (eq (window-get-resizable w) nil) "boolean false")
      (window-set-resizable w t)
      (check (eq (window-get-resizable w) t) "boolean true")
      (let ((a (adjustment-new 0 -1000 1000 1 10 0)))
        (adjustment-set-value a 0.25)
        (check (= (adjustment-get-value a) 0.25d0) "double 0.25")
        (adjustment-set-value a -123.5d0)
        (check (= (adjustment-get-value a) -123.5d0) "negative double")
        (adjustment-set-value a 1/8)
        (check (= (adjustment-get-value a) 0.125d0) "a ratio is sent as a double")
        (adjustment-set-value a 0.1234567d0)
        (check (= (adjustment-get-value a) 0.123457d0) "results have six decimals (GTK-server's limit)")
        (adjustment-set-upper a most-positive-double-float)
        (check (= (adjustment-get-upper a) most-positive-double-float)
               "the largest double goes both ways (GTK uses it as \"unlimited\")")
        (object-unref a))
      (widget-set-margin-start w 17)
      (check (= (widget-get-margin-start w) 17) "integer")
      (window-destroy w))))

(deftest redefinition-and-variadic
  (with-gtk-server ()
    (let ((w (window-new)))
      ;; Alternate between two definitions of g_object_set
      (dotimes (i 3)
        (object-set-string w "title" (format nil "title ~d" i))
        (object-set-int w "margin-start" (* 10 i))
        (check (equal (window-get-title w) (format nil "title ~d" i)) (format nil "g_object_set string, round ~d" i))
        (check (= (widget-get-margin-start w) (* 10 i)) (format nil "g_object_set int, round ~d" i)))
      (window-destroy w))))

(deftest raw-commands
  (with-gtk-server ()
    (check (equal (raw-gtk "gtk_server_version") "2.4.7") "raw-gtk without arguments")
    ;; gtk_server_echo returns the rest of its input line as received, here the quoted string.
    ;; It is unreliable for strings with escapes: GTK-server unescapes the line in place first.
    (check (equal (raw-gtk "gtk_server_echo" "hello world") "\"hello world\"")
           "raw-gtk sends a quoted string and returns the reply unchanged")))

(deftest threads
  (with-gtk-server ()
    (let* ((w (window-new))
           (connection *connection*)
           (errors 0)
           (lock (bt:make-lock))
           (threads (loop for n below 4
                          collect (let ((n n))
                                    (bt:make-thread
                                     (lambda ()
                                       (let ((*connection* connection))
                                         (dotimes (i 300)
                                           (let ((title (format nil "thread ~d call ~d" n i)))
                                             ;; WITH-GUI keeps the set and the get together
                                             (with-gui ()
                                               (window-set-title w title)
                                               (unless (equal (window-get-title w) title)
                                                 (bt:with-lock-held (lock) (incf errors))))))))
                                     :name (format nil "test thread ~d" n))))))
      (mapc #'bt:join-thread threads)
      (check (zerop errors) "4 threads x 300 set/get pairs without mix-ups")
      (window-destroy w))))

(deftest call-speed
  (with-gtk-server ()
    (let* ((w (window-new))
           (n 10000)
           (start (get-internal-real-time)))
      (dotimes (i n) (widget-get-margin-start w))
      (let ((seconds (/ (- (get-internal-real-time) start) internal-time-units-per-second)))
        (format t "~&  ~d calls in ~,3f s: ~d calls per second, ~,1f microseconds per call~%"
                n seconds (round n seconds) (/ (* 1000000 seconds) n)))
      (window-destroy w))))

(deftest abandoned-calls
  (with-gtk-server (:event-loop nil)
    (let ((connection *connection*))
      (flet ((echo (text) (call-gtk (format nil "gtk_server_echo ~a" text))))
        ;; Interrupted while waiting for its reply, like Ctrl-C at the REPL
        (let ((thread (bt:make-thread
                       (lambda ()
                         (let ((*connection* connection))
                           (catch 'interrupted
                             (ezgtk::gtk-call "g_usleep" :void '(:long) 300000)))))))
          (sleep 0.1)
          (bt:interrupt-thread thread (lambda () (throw 'interrupted nil)))
          (bt:join-thread thread))
        (check (eq (ezgtk::connection-unsynchronized connection) :reply-owed)
               "a call interrupted after sending its command leaves a reply owed")
        (check (equal (echo "after-interrupt") "after-interrupt") "the next call gets its own reply")
        (check (null (ezgtk::connection-unsynchronized connection)) "and the connection is in step again")
        ;; Interrupted while sending: half a command went out
        (let ((stream (ezgtk::connection-to-server connection)))
          (write-string "gtk_server_ec" stream)
          (finish-output stream))
        (setf (ezgtk::connection-unsynchronized connection) :write-interrupted)
        (check (equal (echo "after-half") "after-half") "after half a command too")
        ;; Several replies owed at once
        (let ((stream (ezgtk::connection-to-server connection)))
          (format stream "gtk_server_echo a~%gtk_server_echo b~%gtk_server_echo c~%")
          (finish-output stream))
        (setf (ezgtk::connection-unsynchronized connection) :reply-owed)
        (check (equal (echo "after-three") "after-three") "after several unread replies")
        (check (equal (echo "plain") "plain") "and calls go on normally")))))

(deftest server-death
  ;; Calling an unknown function makes GTK-server end itself. With GTK4 it may show an
  ;; error dialog for a moment.
  (with-gtk-server ()
    (let ((condition (handler-case (progn (no-such-function) nil)
                       (gtk-server-died (c) c))))
      (check (typep condition 'gtk-server-died) "an unknown function signals GTK-SERVER-DIED")
      (when condition
        (check (search "gtk_ezgtk_no_such_function" (gtk-server-died-command condition))
               "the condition names the failing command")
        (format t "~&  reported as: ~a~%" condition))
      (check (not (connection-alive-p *connection*)) "the connection is marked stopped")
      (check (typep (handler-case (window-new) (gtk-server-died (c) c)) 'gtk-server-died)
             "later calls signal GTK-SERVER-DIED at once"))))

(deftest no-server
  (let ((*connection* nil))
    (check (typep (handler-case (window-new) (no-gtk-server (c) c)) 'no-gtk-server)
           "calling without a GTK-server signals NO-GTK-SERVER")))
