;;;; Run the Lisp code blocks of the documentation, and make its pictures.
;;;;
;;;;   sbcl --non-interactive --load docs/tools/run-docs.lisp [--end-toplevel-options page.md ...]
;;;;
;;;; Each page runs in a fresh GTK-server and a fresh package that uses CL and EZGTK, its
;;;; blocks in order, as a reader would type them. A block is run when it is marked as
;;;; Lisp, ```lisp or ```{.lisp ...}, and not .norun. With image="name.png", the value of
;;;; the block's last form, a window or widget, is saved as docs/images/name.png. Errors
;;;; are reported with the page and the block, and make the exit status 1.

(require :asdf)
(defvar *docs* (merge-pathnames "../" (make-pathname :name nil :type nil :defaults *load-truename*)))
(push (merge-pathnames "../" *docs*) asdf:*central-registry*)
(asdf:load-system "cl-ez-gtk-server" :verbose nil)

(defpackage #:run-docs (:use #:cl))
(in-package #:run-docs)

(defvar *docs* cl-user::*docs* "The docs directory.")

(defstruct snippet line attributes code)

(defun parse-attributes (info)
  "The attributes of a fence's info string, like lisp or {.lisp .norun image=\"x.png\"}, as
a plist: :CLASSES and the key=value pairs."
  (let ((info (string-trim " {}" info)) (classes '()) (pairs '()))
    (loop with start = 0
          for i = (position-if-not (lambda (c) (char= c #\Space)) info :start start)
          while i
          do (let* ((quote-start (position #\" info :start i))
                    (space (position #\Space info :start i))
                    (equals (position #\= info :start i)))
               (cond ((and equals (or (null space) (< equals space)) quote-start (= quote-start (1+ equals)))
                      (let ((end (position #\" info :start (1+ quote-start))))
                        (push (cons (subseq info i equals) (subseq info (1+ quote-start) end)) pairs)
                        (setf start (1+ end))))
                     (t (let ((word (subseq info i (or space (length info)))))
                          (push (string-left-trim "." word) classes)
                          (setf start (or space (length info))))))))
    (list :classes (nreverse classes) :pairs pairs)))

(defun code-blocks (file)
  "The fenced code blocks of FILE."
  (with-open-file (s file :external-format :utf-8)
    (loop with blocks = '()
          for line = (read-line s nil)
          for n from 1
          while line
          do (when (and (>= (length line) 3) (string= (subseq line 0 3) "```"))
               (let ((attributes (parse-attributes (subseq line 3)))
                     (start n)
                     (code (with-output-to-string (out)
                             (loop for l = (read-line s nil)
                                   do (incf n)
                                   until (or (null l) (and (>= (length l) 3) (string= (subseq l 0 3) "```")))
                                   do (write-line l out)))))
                 (push (make-snippet :line start :attributes attributes :code code) blocks)))
          finally (return (nreverse blocks)))))

(defun runnable-p (snippet)
  (let ((classes (getf (snippet-attributes snippet) :classes)))
    (and (member "lisp" classes :test #'string-equal)
         (not (member "norun" classes :test #'string-equal)))))

(defun run-block (snippet package)
  "Evaluate SNIPPET's forms in PACKAGE; return the last value."
  (let ((*package* package) (value nil))
    (with-input-from-string (s (snippet-code snippet))
      (loop for form = (read s nil s)
            until (eq form s)
            do (setf value (eval form))))
    value))

(defvar *failures* 0)

(defun run-page (file)
  (format t "~&~a~%" (file-namestring file))
  (let* ((name (format nil "DOCS-~:@(~a~)" (pathname-name file)))
         (package (progn (when (find-package name) (delete-package name))
                         (make-package name :use '(:cl :ezgtk)))))
    (ezgtk:start-gtk-server)
    (unwind-protect
         (dolist (snippet (code-blocks file))
           (when (runnable-p snippet)
             (handler-case
                 (let ((value (run-block snippet package))
                       (image (cdr (assoc "image" (getf (snippet-attributes snippet) :pairs) :test #'string=))))
                   (when image
                     ;; Let the window appear and settle before its picture is taken
                     (sleep 0.8)
                     (unless (typep value 'ezgtk:widget)
                       (error "The block ends with ~s, not with the window or widget for ~a." value image))
                     (ezgtk:save-widget-image value (merge-pathnames (concatenate 'string "images/" image) *docs*))
                     (format t "~&  line ~d: ~a~%" (snippet-line snippet) image)))
               (error (e)
                 (incf *failures*)
                 (format t "~&  line ~d: ERROR ~a~%" (snippet-line snippet) e)))))
      (ignore-errors (ezgtk:stop-gtk-server))
      (delete-package package))))

(let ((pages (or (rest (member "--end-toplevel-options" sb-ext:*posix-argv* :test #'string=))
                 (mapcar #'namestring (directory (merge-pathnames "src/*.md" *docs*))))))
  (dolist (page (sort (copy-list pages) #'string<))
    (run-page (pathname page)))
  (format t "~&~:[All code blocks ran.~;~:*~d code block~:p failed.~]~%" (and (plusp *failures*) *failures*))
  (sb-ext:exit :code (if (plusp *failures*) 1 0) :abort t))
