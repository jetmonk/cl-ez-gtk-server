;;;; A minimal test harness, so the tests need no test framework.

(defpackage #:cl-ez-gtk-server/tests
  (:use #:cl #:cl-ez-gtk-server)
  (:export #:run-tests))

(in-package #:cl-ez-gtk-server/tests)

(defvar *tests* '() "Test names in the order they were defined.")
(defvar *failures* 0)
(defvar *checks* 0)

(defmacro deftest (name &body body)
  `(progn
     (defun ,name () ,@body)
     (setf *tests* (append (remove ',name *tests*) (list ',name)))
     ',name))

(defmacro check (form &optional description)
  "Count FORM as one check; report it if it is false or signals an error."
  `(progn
     (incf *checks*)
     (handler-case
         (unless ,form
           (incf *failures*)
           (format t "~&  FAIL: ~a~%" ,(or description (format nil "~s" form))))
       (error (e)
         (incf *failures*)
         (format t "~&  ERROR in ~a:~%    ~a~%" ,(or description (format nil "~s" form)) e)))))

(defun server-program ()
  "The GTK-server to test with: $EZGTK_SERVER, or *GTK-SERVER-PROGRAM*."
  (or (uiop:getenv "EZGTK_SERVER") *gtk-server-program*))

(defun run-tests (&optional (tests *tests*))
  "Run TESTS and print a summary. Returns true if all checks passed."
  (let ((*failures* 0) (*checks* 0)
        (*gtk-server-program* (server-program)))
    (format t "~&Testing with ~a~%" *gtk-server-program*)
    (dolist (test tests)
      (format t "~&~(~a~)~%" test)
      (handler-case (funcall test)
        (error (e)
          (incf *failures*)
          (format t "~&  ERROR: ~a~%" e))))
    (format t "~&~d checks, ~d failed~%" *checks* *failures*)
    (zerop *failures*)))
