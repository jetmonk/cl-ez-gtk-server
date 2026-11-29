;;;; Tests for WITH-BATCH.

(in-package #:cl-ez-gtk-server/tests)

(defun build-labels (box n)
  "Add N labels to BOX, each with a few properties: about 8 calls per label, one of them
(creating the label) returning a value."
  (dotimes (i n)
    (add-child box (make-instance 'label :label (format nil "Label ~d" i) :halign :start
                                         :margin 2 :css-class "dim-label"))))

(deftest batch-results
  (with-gtk-server (:event-loop nil)
    (let ((box (make-instance 'box :orientation :vertical)))
      (with-batch ()
        (build-labels box 50)
        (check (ezgtk::connection-batch *connection*) "calls that return nothing are queued")
        (let ((l (first (children box))))
          (setf (label l) "changed")
          (check (equal (label l) "changed") "a read inside the batch sees the queued calls")
          (check (null (ezgtk::connection-batch *connection*)) "and has sent the queue")))
      (check (null (ezgtk::connection-batch *connection*)) "the end of the batch sends the rest")
      (check (= (length (children box)) 50) "all children added")
      (check (equal (label (car (last (children box)))) "Label 49") "properties set, in order")
      (check (= (margin-start (second (children box))) 2) "toolkit initargs set")
      (check (eq (ezgtk::gtk-object-handle (parent (third (children box))))
                 (ezgtk::gtk-object-handle box))
             "GTK agrees about the tree")
      ;; A function used for the first time inside a batch: its definition is queued too
      (let ((l (make-instance 'label)))
        (with-batch ()
          (ezgtk::gtk-call "gtk_label_set_selectable" :void '(:widget :bool) l t)
          (with-batch ()                ; nested: part of the outer batch
            (setf (wrap l) t)))
        (check (and (selectable l) (wrap l)) "definitions queued ahead of their calls; nesting")))
    (check (null (glib-warnings)) "no GLib warnings")))

(deftest batch-chunks
  (with-gtk-server (:event-loop nil)
    (let ((box (make-instance 'box)))
      (let ((*batch-chunk-bytes* 100))
        (with-batch () (build-labels box 30)))
      (check (= (length (children box)) 30) "many small chunks")
      (let ((long (make-string 20000 :initial-element #\y))
            (l (first (children box))))
        (with-batch ()
          (setf (label (second (children box))) "before")
          (setf (label l) long)              ; longer than a chunk: sent on its own
          (setf (label (third (children box))) "after"))
        (check (equal (label l) long) "a command longer than a chunk")
        (check (and (equal (label (second (children box))) "before")
                    (equal (label (third (children box))) "after"))
               "the commands around it")))
    (check (equal (multiple-value-list (ezgtk::next-chunk '()))
                  '(nil nil))
           "next-chunk: nothing")
    (let ((*batch-chunk-bytes* 10))
      (check (equal (multiple-value-list (ezgtk::next-chunk '("abc" "def" "0123456789abc" "x")))
                    '(("abc" "def") ("0123456789abc" "x")))
             "next-chunk: stops before a command that does not fit")
      (check (equal (multiple-value-list (ezgtk::next-chunk '("0123456789abc" "x")))
                    '(("0123456789abc") ("x")))
             "next-chunk: a long command alone"))))

(deftest batch-errors
  (with-gtk-server (:event-loop nil)
    ;; GTK-server answers an unknown command with -1, instead of ok
    (let* ((box (make-instance 'box))
           (condition (handler-case
                          (with-batch ()
                            (add-child box (make-instance 'label :label "fine"))
                            (ezgtk::call-gtk-expecting-ok "gtk_ezgtk_no_such_function 1")
                            (setf (label (first (children box))) "queued after the error")
                            nil)
                        (gtk-server-error (c) c))))
      (check (typep condition 'gtk-server-protocol-error) "a wrong reply to a queued command is an error")
      (check (and condition (search "gtk_ezgtk_no_such_function"
                                    (ezgtk::gtk-server-protocol-error-command condition)))
             "naming the command")
      ;; Commands in the same chunk were sent before the reply was read, so they ran
      (check (equal (label (first (children box))) "queued after the error")
             "the rest of its chunk was already sent and ran")
      (check (equal (call-gtk "gtk_server_echo still-in-step") "still-in-step")
             "and the connection is in step afterwards")))
  (with-gtk-server (:event-loop nil)
    (let ((l (make-instance 'label)))
      (handler-case (with-batch ()
                      (setf (label l) "set before the error")
                      (error "an error in the body"))
        (error () nil))
      (check (equal (label l) "set before the error") "an error in the body still sends the queue"))))

(deftest batch-speed
  (with-gtk-server (:event-loop nil)
    (flet ((seconds (thunk)
             (let ((start (get-internal-real-time)))
               (funcall thunk)
               (/ (- (get-internal-real-time) start) internal-time-units-per-second))))
      (let* ((n 300)
             (b1 (make-instance 'box)) (b2 (make-instance 'box))
             (plain (seconds (lambda () (build-labels b1 n))))
             (batched (seconds (lambda () (with-batch () (build-labels b2 n))))))
        (format t "~&  ~d labels: ~,1f ms one call at a time, ~,1f ms in a batch (~,1fx)~%"
                n (* 1000 plain) (* 1000 batched) (/ plain batched))
        (check (< batched plain) "a batch is faster")))))

(deftest no-redefinitions
  (with-gtk-server (:event-loop nil)
    (let ((labels (loop repeat 3 collect (make-instance 'label :label "x" :css-name "tagged"))))
      ;; Warm up: every definition sent once
      (dolist (l labels) (setf (label l) "a" (margin-top l) 1 (wrap l) t (xalign l) 0.5))
      (let ((out (make-string-output-stream)))
        (let ((*debug* t) (*trace-output* out))
          (dolist (l labels) (setf (label l) "b" (margin-top l) 2 (wrap l) nil (xalign l) 0.25))
          (make-instance 'label :label "y" :css-name "tagged"))
        (let ((log (get-output-stream-string out)))
          (check (not (search "gtk_server_define" log))
                 "properties of alternating types need no redefinitions")
          (check (search "g_object_set@string" log) "tagged g_object_set"))))
    (check (equal (label (make-instance 'label :label "plain")) "plain") "creation with a tagged g_object_new")))
