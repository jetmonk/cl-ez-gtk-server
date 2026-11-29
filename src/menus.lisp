;;;; Menus and keyboard shortcuts.
;;;;
;;;;   (menu-bar :menu '(("File" ("New" new-file :shortcut "<Primary>n")
;;;;                             ("Open…" open-file :shortcut "<Primary>o")
;;;;                             :separator
;;;;                             ("Quit" quit :shortcut "<Primary>q"))
;;;;                     ("View" ("Word wrap" toggle-wrap :toggle t :checked t)
;;;;                             ("Size" ("Small" set-size :radio :small)
;;;;                                     ("Large" set-size :radio :large)))))
;;;;   (menu-button :icon-name "open-menu-symbolic" :menu '(("About" about)))
;;;;   (add-shortcut window "<Primary>s" 'save-file)
;;;;
;;;; GTK4 builds menus from a model (GMenu) whose items name actions (GSimpleAction).
;;;; Each menu-bar, menu-button or widget given shortcuts has an action group of its own,
;;;; named "ezgtk", with one action per handler, so it works wherever it is in the layout.
;;;; Shortcuts belong to a GtkShortcutController of global scope: they work anywhere in the
;;;; window. A handler is called with the window, the widget the menu or shortcut belongs
;;;; to, and for toggles and radio items the new :STATE.

(in-package #:cl-ez-gtk-server)

(defclass menu-action (gtk-object)
  ((owner :initarg :owner :reader action-owner
          :documentation "The widget whose action group holds the action.")
   (handler :initarg :handler :reader action-handler)
   (action-name :initarg :action-name :reader action-name)
   (kind :initarg :kind :reader action-kind :documentation ":PLAIN, :TOGGLE or :RADIO.")
   (choices :initform '() :accessor action-choices
            :documentation "For a radio action: (value . target string), one per item."))
  (:documentation "A GSimpleAction, run by menu items and shortcuts."))

(defparameter +shortcut-scope-global+ 2 "GTK_SHORTCUT_SCOPE_GLOBAL.")

(defvar *action-counter* 0)

(defun action-name-for (handler)
  "An action name for HANDLER: GTK allows letters, digits, - and . only."
  (if (symbolp handler)
      (substitute-if #\- (lambda (c) (not (or (alphanumericp c) (char= c #\-) (char= c #\.))))
                     (string-downcase (symbol-name handler)))
      (format nil "action-~d" (incf *action-counter*))))

(defun radio-target (value)
  "The string a radio item's VALUE is in GTK."
  (typecase value
    (string value)
    (symbol (string-downcase (symbol-name value)))
    (t (princ-to-string value))))

(defun find-action (owner handler)
  "OWNER's action for HANDLER, or NIL."
  (find handler (getf (extra owner) :actions) :key #'action-handler :test #'equal))

(defun owner-action (owner handler)
  (or (find-action owner handler)
      (error "~s has no menu item or shortcut for ~s." owner handler)))

(defun ensure-action-group (owner)
  (or (getf (extra owner) :action-group)
      (let ((group (gtk-call "g_simple_action_group_new" :pointer '())))
        ;; The widget takes a reference of its own
        (gtk-call "gtk_widget_insert_action_group" :void '(:widget :string :pointer) owner "ezgtk" group)
        (gtk-call "g_object_unref" :void '(:pointer) group)
        (setf (getf (extra owner) :action-group) group))))

(defun ensure-action (owner handler &key (kind :plain) checked)
  "OWNER's action for HANDLER, created on first use. For a :TOGGLE, CHECKED is its first
state; for a :RADIO, the target string of the item that is chosen first."
  (or (let ((action (find-action owner handler)))
        (when (and action (not (eq (action-kind action) kind)))
          (error "~s is used for menu items of different kinds (~(~a~) and ~(~a~))."
                 handler (action-kind action) kind))
        action)
      (let* ((connection (object-connection owner))
             (name (let ((name (action-name-for handler)))
                     (if (find name (getf (extra owner) :actions) :key #'action-name :test #'equal)
                         (format nil "~a-~d" name (incf *action-counter*))
                         name)))
             (handle (ecase kind
                       (:plain (gtk-call "g_simple_action_new" :pointer '(:string :null) name))
                       (:toggle (gtk-call "g_simple_action_new_stateful" :pointer '(:string :null :pointer) name
                                          (gtk-call "g_variant_new_boolean" :pointer '(:bool) checked)))
                       ;; The parameter type is G_VARIANT_TYPE_STRING, which is the string "s"
                       (:radio (gtk-call "g_simple_action_new_stateful" :pointer '(:string :string :pointer) name "s"
                                         (gtk-call "g_variant_new_string" :pointer '(:string) checked)))))
             (action (let ((*connection* connection))
                       (make-instance 'menu-action :handle handle :owner owner :handler handler
                                                   :action-name name :kind kind)))
             (key (format nil "ezgtk-~d-action" handle)))
        (gtk-call "g_action_map_add_action" :void '(:pointer :pointer) (ensure-action-group owner) handle)
        (gtk-call "g_object_unref" :void '(:pointer) handle)
        ;; GIO toggles a toggle action, and sets a radio action to the item's target, when
        ;; nothing handles activate itself; the toolkit watches the state
        (call-gtk-expecting-ok (format nil "gtk_server_connect ~d ~a ~a" handle
                                       (if (eq kind :plain) "activate" "notify::state") key)
                               connection)
        (setf (gethash key (connection-event-keys connection))
              (list action 'menu-chosen (ecase kind (:plain nil) (:toggle :action-boolean) (:radio :action-string))))
        (setf (getf (extra owner) :actions) (append (getf (extra owner) :actions) (list action)))
        action)))

(defmethod object-forgotten :after ((object gtk-object))
  ;; The actions go with the widget whose group holds them
  (dolist (action (getf (extra object) :actions))
    (forget-object action)))

;;; Choosing

(defgeneric menu-chosen (action &key &allow-other-keys)
  (:documentation "A menu item or shortcut ran ACTION. The default method calls its handler
with the window, the widget the menu belongs to, and :STATE for toggles (T or NIL) and
radio items (the item's value).")
  (:method ((action menu-action) &key (state nil state-p))
    (let ((owner (action-owner action)))
      (apply (action-handler action) (window-of owner) owner
             (when state-p
               (list :state (if (eq (action-kind action) :radio)
                                (car (rassoc state (action-choices action) :test #'equal))
                                state)))))))

;;; Shortcuts

(defun ensure-shortcut-controller (owner)
  (or (getf (extra owner) :shortcut-controller)
      (let ((controller (gtk-call "gtk_shortcut_controller_new" :pointer '())))
        (gtk-call "gtk_shortcut_controller_set_scope" :void '(:pointer :int) controller +shortcut-scope-global+)
        ;; The widget owns the controller
        (gtk-call "gtk_widget_add_controller" :void '(:widget :pointer) owner controller)
        (setf (getf (extra owner) :shortcut-controller) controller))))

(defun add-action-shortcut (owner trigger action &optional target)
  (let ((parsed (gtk-call "gtk_shortcut_trigger_parse_string" :pointer '(:string) trigger)))
    (unless parsed
      (error "~s is not a keyboard shortcut. Write them like \"<Primary>s\", \"<Shift><Primary>z\" or \"F5\"." trigger))
    ;; The shortcut takes over the trigger and the action, the controller the shortcut
    (let ((shortcut (gtk-call "gtk_shortcut_new" :pointer '(:pointer :pointer) parsed
                              (gtk-call "gtk_named_action_new" :pointer '(:string)
                                        (format nil "ezgtk.~a" (action-name action))))))
      (when target
        (gtk-call "gtk_shortcut_set_arguments" :void '(:pointer :pointer) shortcut
                  (gtk-call "g_variant_new_string" :pointer '(:string) target)))
      (gtk-call "gtk_shortcut_controller_add_shortcut" :void '(:pointer :pointer)
                (ensure-shortcut-controller owner) shortcut))))

(defun add-shortcut (widget trigger handler)
  "Call HANDLER, with the window and WIDGET, when the keys TRIGGER are pressed anywhere in
WIDGET's window. TRIGGER is like \"<Primary>s\": <Primary> is Command on macOS and
Control elsewhere; there are also <Control>, <Shift>, <Alt> and <Meta>, and keys like
F5, Delete or Escape."
  (with-batch ((object-connection widget))
    (add-action-shortcut widget trigger (ensure-action widget handler)))
  handler)

(defmethod apply-toolkit-initargs :after ((window window) initargs)
  (destructuring-bind (&key shortcuts &allow-other-keys) initargs
    (loop for (trigger handler) in shortcuts
          do (add-shortcut window trigger handler))))

(declare-initargs window shortcuts)

;;; Menus

(defun action-item-p (item)
  "True for (\"Label\" handler ...), false for a submenu (\"Label\" item ...)."
  (and (consp item) (rest item)
       (let ((second (second item)))
         (or (and (symbolp second) (not (keywordp second)) second) (functionp second)))))

(defun radio-choices (items)
  "Handler -> target of its first chosen item, for the radio items in ITEMS and below."
  (let ((table '()))
    (labels ((walk (items)
               (dolist (item items)
                 (cond ((action-item-p item)
                        (destructuring-bind (label handler &key (radio nil radio-p) checked &allow-other-keys) item
                          (declare (ignore label))
                          (when radio-p
                            (let ((entry (assoc handler table :test #'equal)))
                              (cond ((null entry) (push (cons handler (radio-target radio)) table))
                                    (checked (setf (cdr entry) (radio-target radio))))))))
                       ((consp item) (walk (rest item)))))))
      (walk items))
    table))

(defun build-menu (owner items radio-choices)
  "A new GMenu for ITEMS, with OWNER's actions."
  (let ((menu (gtk-call "g_menu_new" :pointer '()))
        (sections (let ((sections (list '())))
                    (dolist (item items) (if (eq item :separator) (push '() sections) (push item (first sections))))
                    (reverse (mapcar #'reverse sections)))))
    (flet ((fill-section (section items)
             (dolist (item items)
               (cond ((action-item-p item)
                      (destructuring-bind (label handler &key shortcut toggle (radio nil radio-p) checked (enabled t)) item
                        (let* ((kind (cond (radio-p :radio) (toggle :toggle) (t :plain)))
                               (action (ensure-action owner handler :kind kind
                                                                    :checked (if radio-p
                                                                                 (cdr (assoc handler radio-choices :test #'equal))
                                                                                 checked)))
                               (detailed (format nil "ezgtk.~a" (action-name action)))
                               (target (and radio-p (radio-target radio)))
                               (menu-item (gtk-call "g_menu_item_new" :pointer '(:string :null) label)))
                          (when target
                            (pushnew (cons radio target) (action-choices action) :test #'equal))
                          (if target
                              (gtk-call "g_menu_item_set_action_and_target_value" :void '(:pointer :string :pointer)
                                        menu-item detailed (gtk-call "g_variant_new_string" :pointer '(:string) target))
                              (gtk-call "g_menu_item_set_detailed_action" :void '(:pointer :string) menu-item detailed))
                          (when shortcut
                            ;; The menu shows it; the controller makes it work
                            (gtk-call "g_menu_item_set_attribute_value" :void '(:pointer :string :pointer) menu-item "accel"
                                      (gtk-call "g_variant_new_string" :pointer '(:string) shortcut))
                            (add-action-shortcut owner shortcut action target))
                          (unless enabled
                            (gtk-call "g_simple_action_set_enabled" :void '(:pointer :bool) action nil))
                          (gtk-call "g_menu_append_item" :void '(:pointer :pointer) section menu-item)
                          (gtk-call "g_object_unref" :void '(:pointer) menu-item))))
                     ((and (consp item) (stringp (first item)))
                      (let ((submenu (build-menu owner (rest item) radio-choices)))
                        (gtk-call "g_menu_append_submenu" :void '(:pointer :string :pointer) section (first item) submenu)
                        (gtk-call "g_object_unref" :void '(:pointer) submenu)))
                     (t (error "~s is not a menu item. Items are (\"Label\" handler ...), (\"Label\" item ...) or :SEPARATOR."
                               item))))))
      (if (rest sections)
          ;; Separators divide the menu into sections, which GTK draws with lines between them
          (dolist (items sections)
            (let ((section (gtk-call "g_menu_new" :pointer '())))
              (fill-section section items)
              (gtk-call "g_menu_append_section" :void '(:pointer :null :pointer) menu section)
              (gtk-call "g_object_unref" :void '(:pointer) section)))
          (fill-section menu (first sections))))
    menu))

(defgeneric menu (widget)
  (:documentation "The menu of a menu-bar or menu-button, as given. SETF replaces it.

A menu is a list of items:
  (\"Label\" handler)               calls HANDLER when chosen
  (\"Label\" handler :shortcut \"<Primary>o\")   also when the keys are pressed
  (\"Label\" handler :toggle t)     a check item; :CHECKED T to start checked
  (\"Label\" handler :radio value)  one of the items of HANDLER, VALUE when chosen;
                                    :CHECKED T for the one chosen first
  (\"Label\" item ...)              a submenu
  :separator                       a line between groups of items
Any item can have :ENABLED NIL. A menu-bar's items are submenus, like (\"File\" ...).")
  (:method ((widget gtk-object)) (getf (extra widget) :menu)))

(defgeneric (setf menu) (items widget)
  (:method (items (widget gtk-object))
    (with-batch ((object-connection widget))
      (let ((model (build-menu widget items (radio-choices items))))
        (etypecase widget
          (menu-bar (gtk-call "gtk_popover_menu_bar_set_menu_model" :void '(:widget :pointer) widget model))
          (menu-button (gtk-call "gtk_menu_button_set_menu_model" :void '(:widget :pointer) widget model)))
        (gtk-call "g_object_unref" :void '(:pointer) model)))
    (setf (getf (extra widget) :menu) items)))

(declare-initargs menu-bar menu)
(declare-initargs menu-button menu)

(defmethod apply-toolkit-initargs :after ((widget menu-bar) initargs)
  (destructuring-bind (&key menu &allow-other-keys) initargs
    (when menu (setf (menu widget) menu))))

(defmethod apply-toolkit-initargs :after ((widget menu-button) initargs)
  (destructuring-bind (&key menu &allow-other-keys) initargs
    (when menu (setf (menu widget) menu))))

;;; Enabling and state

(defgeneric action-enabled (widget handler)
  (:documentation "True if the menu items and shortcuts of HANDLER in WIDGET can be used.
SETF to NIL greys the items out and disables the shortcuts.")
  (:method ((widget gtk-object) handler)
    (gtk-call "g_action_get_enabled" :bool '(:pointer) (owner-action widget handler))))

(defgeneric (setf action-enabled) (enabled widget handler)
  (:method (enabled (widget gtk-object) handler)
    (gtk-call "g_simple_action_set_enabled" :void '(:pointer :bool) (owner-action widget handler) enabled)
    enabled))

(defgeneric action-state (widget handler)
  (:documentation "Whether HANDLER's toggle item in WIDGET is checked, or which of its radio
items is chosen (its value). SETF changes it, which calls the handler, as choosing the
item does.")
  (:method ((widget gtk-object) handler)
    (let* ((action (owner-action widget handler))
           (variant (gtk-call "g_action_get_state" :pointer '(:pointer) action)))
      (unless variant (error "~s is not a toggle or radio item." handler))
      (unwind-protect
           (ecase (action-kind action)
             (:toggle (gtk-call "g_variant_get_boolean" :bool '(:pointer) variant))
             (:radio (let ((target (gtk-call "g_variant_get_string" :string '(:pointer :null) variant)))
                       (car (rassoc target (action-choices action) :test #'equal)))))
        (gtk-call "g_variant_unref" :void '(:pointer) variant)))))

(defgeneric (setf action-state) (state widget handler)
  (:method (state (widget gtk-object) handler)
    (let ((action (owner-action widget handler)))
      (gtk-call "g_simple_action_set_state" :void '(:pointer :pointer) action
                (ecase (action-kind action)
                  (:toggle (gtk-call "g_variant_new_boolean" :pointer '(:bool) state))
                  (:radio (gtk-call "g_variant_new_string" :pointer '(:string)
                                    (or (cdr (assoc state (action-choices action) :test #'equal))
                                        (error "~s is not a value of the radio items of ~s." state handler))))
                  (:plain (error "~s is not a toggle or radio item." handler))))
      state)))
