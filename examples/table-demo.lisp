;;;; A file browser: a column-view of the files in a directory. Click a title to sort;
;;;; double-click a folder to open it.
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server")
;;;;   (load "examples/table-demo.lisp")
;;;;   (ezgtk-table:browse)                  ; your home directory
;;;;   (ezgtk-table:browse "/usr/local/")

(defpackage #:ezgtk-table
  (:use #:cl #:ezgtk)
  (:export #:browse))

(in-package #:ezgtk-table)

(define-window browser ()
  ((directory :initform nil :accessor browser-directory))
  (:default-size 600 500)
  (:layout
    (column :margin 12
      (row (button :label "Up" :on-click 'go-up)
           (label :name place :halign :start :hexpand t))
      (scrolled :expand t
        (column-view :name files
                     :columns '(("" :kind :icon :sortable nil)
                                ("Name" :expand t)
                                ("Size" :kind :number)
                                ("Hidden" :kind :check))
                     :on-change 'file-selected :on-activate 'file-opened))
      (label :name status :halign :start :css-class "dim-label"))))

(defun file-size (path)
  (ignore-errors (with-open-file (s path :element-type '(unsigned-byte 8)) (file-length s))))

(defun entry-row (path directoryp)
  "A row: icon, name, size, hidden; the path stays in the row, but is not shown."
  (let ((name (if directoryp
                  (car (last (pathname-directory path)))
                  (file-namestring path))))
    (list (if directoryp "folder" "text-x-generic")
          name
          (if directoryp "" (or (file-size path) ""))
          (and (plusp (length name)) (char= (char name 0) #\.))
          path
          directoryp)))

(defun show-directory (w directory)
  (let ((directory (uiop:ensure-directory-pathname directory)))
    (setf (browser-directory w) directory
          (rows (files w)) (append (mapcar (lambda (d) (entry-row d t)) (uiop:subdirectories directory))
                                   (mapcar (lambda (f) (entry-row f nil)) (uiop:directory-files directory)))
          (label (place w)) (namestring directory)
          (label (status w)) (format nil "~d items" (length (rows (files w)))))))

(define-handler file-selected ((w browser) view)
  (let ((row (selected-row view)))
    (when row
      (setf (label (status w)) (format nil "~a~@[, ~:d bytes~]" (second row)
                                       (and (integerp (third row)) (third row)))))))

(define-handler file-opened ((w browser) view &key row)
  (when (sixth row)
    (show-directory w (fifth row))))

(define-handler go-up ((w browser))
  (let ((parent (uiop:pathname-parent-directory-pathname (browser-directory w))))
    (show-directory w parent)))

(defun browse (&optional (directory (user-homedir-pathname)))
  "Open a file browser on DIRECTORY."
  (unless (and *connection* (connection-alive-p *connection*))
    (start-gtk-server))
  (let ((w (open-window 'browser)))
    (show-directory w directory)
    w))
