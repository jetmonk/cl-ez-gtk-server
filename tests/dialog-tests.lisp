;;;; Tests for asynchronous calls and dialogs. Nobody answers the dialogs: they are ended
;;;; through a GCancellable, cancelled before or while they are shown.

(in-package #:cl-ez-gtk-server/tests)

(deftest async-calls
  (with-gtk-server (:event-loop nil)
    ;; A GIO call with a real result: the size of a file
    (let* ((path (uiop:native-namestring (asdf:system-relative-pathname "cl-ez-gtk-server" "cl-ez-gtk-server.asd")))
           (file (ezgtk::gtk-call "g_file_new_for_path" :pointer '(:string) path))
           (result (ezgtk::call-async
                    (lambda (callback data)
                      (ezgtk::gtk-call "g_file_query_info_async" :void '(:pointer :string :int :int :null :pointer :pointer)
                                       file "standard::size" 0 0 callback data))))
           (info (ezgtk::gtk-call "g_file_query_info_finish" :pointer '(:pointer :pointer :null) file result)))
      (check info "the call ends with a result")
      (check (= (ezgtk::gtk-call "g_file_info_get_size" :long '(:pointer) info)
                (with-open-file (s path :element-type '(unsigned-byte 8)) (file-length s)))
             "and the _finish function reads it")
      (ezgtk::gtk-call "g_object_unref" :void '(:pointer) result)
      (ezgtk::gtk-call "g_object_unref" :void '(:pointer) info)
      (ezgtk::gtk-call "g_object_unref" :void '(:pointer) file)
      (check (notany (lambda (k) (search "ezgtk-async" k))
                     (alexandria-free-hash-keys (ezgtk::connection-event-keys *connection*)))
             "the key is forgotten afterwards")))
  ;; From another thread while the event loop thread runs
  (with-gtk-server ()
    (let* ((file (ezgtk::gtk-call "g_file_new_for_path" :pointer '(:string) "/"))
           (result (ezgtk::call-async
                    (lambda (callback data)
                      (ezgtk::gtk-call "g_file_query_info_async" :void '(:pointer :string :int :int :null :pointer :pointer)
                                       file "standard::type" 0 0 callback data)))))
      (check result "with the event loop thread running")
      (ezgtk::gtk-call "g_object_unref" :void '(:pointer) result)
      (ezgtk::gtk-call "g_object_unref" :void '(:pointer) file))))

(defun alexandria-free-hash-keys (table)
  (loop for k being the hash-keys of table collect k))

;; A GCancellable cancelled before the dialog starts does not end it: the dialogs only
;; listen for its "cancelled" signal. So it is cancelled while the dialog is shown.
(defmacro with-cancelled-dialogs ((&key (after 0.3)) &body body)
  "Run BODY with each dialog cancelled AFTER seconds, while it is shown."
  `(let ((ezgtk::*dialog-cancellable* nil))
     (flet ((cancelling (thunk)
              (let ((cancellable (ezgtk::gtk-call "g_cancellable_new" :pointer '()))
                    (start (get-internal-real-time)))
                (setf ezgtk::*dialog-cancellable* cancellable)
                (add-loop-task (lambda ()
                                 (if (> (- (get-internal-real-time) start) (* ,after internal-time-units-per-second))
                                     (progn (ezgtk::gtk-call "g_cancellable_cancel" :void '(:pointer) cancellable) nil)
                                     0.05)))
                (unwind-protect (funcall thunk)
                  (ezgtk::gtk-call "g_object_unref" :void '(:pointer) cancellable)))))
       (macrolet ((cancelled (form) `(cancelling (lambda () ,form))))
         ,@body))))

(deftest dialogs-cancelled
  (with-gtk-server (:event-loop nil)
    (with-cancelled-dialogs ()
      (check (null (cancelled (choose-file))) "choose-file")
      (check (null (cancelled (choose-file :mode :save :name "x.txt" :folder (user-homedir-pathname)
                                           :filters '(("Text" "*.txt") ("All" "*")))))
             "choose-file :save, with a folder, a name and filters")
      (check (null (cancelled (choose-file :mode :folder))) "choose-file :folder")
      (check (null (cancelled (choose-file :mode :open-multiple))) "choose-file :open-multiple")
      (check (null (cancelled (ask-question "Really?" :detail "More text" :buttons '("No" "Yes"))))
             "ask-question, without a cancel button")
      (check (equal (cancelled (ask-question "Really?" :buttons '("No" "Yes") :cancel "No")) "No")
             "ask-question: the cancel button")
      (check (null (cancelled (show-message "Hello"))) "show-message")
      (check (null (cancelled (choose-color :initial "#3366cc" :alpha t))) "choose-color")
      (check (null (cancelled (choose-font :initial "Sans 12"))) "choose-font"))
    (check (null (glib-warnings)) "no GLib warnings")))

(deftest dialogs-with-parent
  (with-gtk-server ()
    ;; With the event loop thread running, from this thread, over a window
    (let ((w (make-instance 'window :title "Parent" :default-width 300 :default-height 200)))
      (setf (visible w) t)
      (sleep 0.2)
      (let ((start (get-internal-real-time)))
        (with-cancelled-dialogs (:after 0.5)
          (check (null (cancelled (choose-file :parent w))) "a file dialog over a window"))
        (check (> (- (get-internal-real-time) start) (* 0.4 internal-time-units-per-second))
               "it waited for the dialog"))
      (with-cancelled-dialogs ()
        (check (equal (cancelled (ask-question "Over a window" :buttons '("Cancel" "OK") :cancel "Cancel" :parent w))
                      "Cancel")
               "an alert over a window"))
      (check (string= (call-gtk "gtk_server_echo still-in-step") "still-in-step") "the connection is in step"))
    (check (null (glib-warnings)) "no GLib warnings")))

(deftest colour-strings
  (check (equal (ezgtk::color-string '(1 0.5 0)) "rgba(255,128,0,1.0)") "a list as a colour string")
  (check (equal (ezgtk::color-string "#123456") "#123456") "a string stays")
  (check (equal (ezgtk::parse-color-string "rgb(255,0,51)") '(1d0 0d0 0.2d0 1d0)) "rgb()")
  (check (equal (ezgtk::parse-color-string "rgba(0,255,0,0.5)") '(0d0 1d0 0d0 0.5d0)) "rgba()"))

(deftest font-descriptions
  (with-gtk-server (:event-loop nil)
    (check (equal (font-css "Sans Bold Italic 12")
                  "font-family: \"Sans\"; font-size: 12.0pt; font-weight: 700; font-style: italic;")
           "family, size, weight and style")
    (check (equal (font-css "Monospace 10.5")
                  "font-family: \"Monospace\"; font-size: 10.5pt; font-weight: 400; font-style: normal;")
           "a fractional size")
    (check (equal (font-css "Serif") "font-family: \"Serif\"; font-weight: 400; font-style: normal;")
           "no size")))
