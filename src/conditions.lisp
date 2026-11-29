;;;; Conditions signalled by the connection layer.

(in-package #:cl-ez-gtk-server)

(define-condition gtk-server-error (error)
  ()
  (:documentation "Superclass of all errors about the GTK-server connection."))

(define-condition no-gtk-server (gtk-server-error)
  ()
  (:report "No GTK-server is running. Call START-GTK-SERVER or use WITH-GTK-SERVER."))

(define-condition gtk-server-died (gtk-server-error)
  ((command :initarg :command :initform nil :reader gtk-server-died-command)
   (exit-code :initarg :exit-code :initform nil :reader gtk-server-died-exit-code)
   (error-output :initarg :error-output :initform nil :reader gtk-server-died-error-output))
  (:report (lambda (c stream)
             (format stream "GTK-server stopped~@[ with exit code ~a~]~@[ after the command~%  ~a~]"
                     (gtk-server-died-exit-code c) (gtk-server-died-command c))
             (let ((err (gtk-server-died-error-output c)))
               (when (and err (plusp (length err)))
                 (format stream "~%Its error output:~%~a" err)))))
  (:documentation "GTK-server exited, usually because of an error in a command.
GTK-server ends itself on errors such as an unknown function or a wrong
amount of arguments."))

(define-condition property-not-readable (error)
  ((object :initarg :object :reader property-not-readable-object)
   (property :initarg :property :reader property-not-readable-property))
  (:report (lambda (c stream)
             (format stream "The property ~a of ~s has no getter function, and GTK-server cannot ~
                             read strings or objects with g_object_get."
                     (property-not-readable-property c) (property-not-readable-object c))))
  (:documentation "A string or object property without a getter function was read."))

(define-condition gtk-server-protocol-error (gtk-server-error)
  ((command :initarg :command :reader gtk-server-protocol-error-command)
   (reply :initarg :reply :reader gtk-server-protocol-error-reply)
   (expected :initarg :expected :reader gtk-server-protocol-error-expected))
  (:report (lambda (c stream)
             (format stream "Unexpected reply from GTK-server: ~s~%  to the command ~a~%  expected ~a"
                     (gtk-server-protocol-error-reply c)
                     (gtk-server-protocol-error-command c)
                     (gtk-server-protocol-error-expected c))))
  (:documentation "A reply from GTK-server could not be understood."))

(define-condition gtk-server-feature-missing (warning)
  ((command :initarg :command :reader gtk-server-feature-missing-command)
   (consequence :initarg :consequence :reader gtk-server-feature-missing-consequence))
  (:report (lambda (c stream)
             (format stream "This GTK-server does not know the command ~a, so ~a.~%~
                             Install a newer gtk-server-jetmonk: ~
                             https://github.com/jetmonk/gtk-server-jetmonk"
                     (gtk-server-feature-missing-command c)
                     (gtk-server-feature-missing-consequence c))))
  (:documentation "The running GTK-server is too old for a feature of the toolkit, which
therefore does not work; the toolkit goes on without it.  MUFFLE-WARNING
silences it."))
