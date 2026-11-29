;;;; Package definition.

(defpackage #:cl-ez-gtk-server
  (:nicknames #:ezgtk)
  (:use #:cl)
  (:export
   ;; Connection (layer 1)
   #:*gtk-server-program*
   #:*connection*
   #:*debug*
   #:connection
   #:connection-alive-p
   #:connection-toolkit
   #:start-gtk-server
   #:stop-gtk-server
   #:with-gtk-server
   #:call-gtk
   #:raw-gtk
   #:with-batch
   #:*batch-chunk-bytes*
   #:with-gui
   ;; Function definitions
   #:define-gtk-function
   #:gtk-call
   ;; Argument and result conversion
   #:object-handle
   ;; Object model (layer 2); classes and property accessors are exported by
   ;; DEFINE-GTK-CLASS, enum names by DEFINE-GTK-ENUM
   #:gtk-object
   #:define-gtk-class
   #:define-gtk-enum
   #:property
   #:find-object
   #:enum-keywords
   #:enum-value
   #:enum-from-value
   #:add-child
   #:remove-child
   #:children
   #:container
   #:destroy
   #:property-not-readable
   ;; Events (layer 3)
   #:clicked
   #:activated
   #:toggled
   #:changed
   #:close-requested
   #:event-handler
   #:define-handler
   #:window-of
   #:pump
   #:dispatch-events
   #:process-events
   #:start-event-loop
   #:stop-event-loop
   #:run
   #:open-windows
   #:pointer-pressed
   #:pointer-released
   #:pointer-moved
   #:pointer-scrolled
   #:key-pressed
   #:add-loop-task
   #:remove-loop-task
   #:object-forgotten
   #:*handler-errors*
   #:*poll-interval*
   ;; Windows and layout (layer 4)
   #:define-window
   #:open-window
   #:build-layout
   #:row
   #:column
   #:part-name
   ;; Widgets beyond their properties
   #:items
   #:selected-text
   #:tab-label
   #:current-child
   #:date
   #:selected-child
   #:selected-children
   #:rows
   #:add-row
   #:row-at
   #:cell
   #:selected-row
   #:sort-by
   #:minimum
   #:maximum
   #:step-size
   #:value
   #:filename
   #:*list-row-template*
   ;; Dialogs
   #:choose-file
   #:ask-question
   #:show-message
   #:choose-color
   #:choose-font
   #:font-css
   ;; Menus and shortcuts
   #:menu
   #:menu-chosen
   #:menu-action
   #:action-owner
   #:action-handler
   #:add-shortcut
   #:action-enabled
   #:action-state
   ;; Appearance
   #:*default-css*
   #:load-css
   #:unload-css
   #:set-application-icon
   #:add-css-class
   #:remove-css-class
   #:css-class-p
   #:*macos-css*
   #:connection-look
   #:save-widget-image
   ;; Conditions
   #:gtk-server-error
   #:gtk-server-died
   #:gtk-server-died-command
   #:gtk-server-died-exit-code
   #:gtk-server-died-error-output
   #:no-gtk-server
   #:gtk-server-protocol-error
   #:gtk-server-feature-missing))
