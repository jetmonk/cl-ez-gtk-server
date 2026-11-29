# Widget reference

This chapter is generated from the toolkit (`docs/tools/make-reference.lisp`).

Each widget is a class; `make-instance` creates one, and a layout form like
`(button :label "OK")` does the same in `define-window`. Every property is an
accessor and, unless it is read-only, an initarg and a `setf`-able place:
`(label b)`, `(setf (label b) "OK")`, `(make-instance 'button :label "OK")`.
A class also has the properties of the classes it is a kind of; all widgets have
those of `widget`.

Properties whose values come from a fixed set take keywords, like `:center`;
`(enum-keywords 'align)` lists them. An event is given as an initarg with a
function, like `:on-click 'save`, and calls the generic function shown with the
window, the widget and the event data as keyword arguments. The pictures show
the macOS look.

## Windows and containers

### window

A top-level window. It holds one child, and optionally a header bar as its title bar.

GTK class `GtkWindow`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-close` | `close-requested` |  |

| Property | Type | Description |
|---|---|---|
| `application` | a GtkApplication | The `GtkApplication` associated with the window. |
| `child` | a `widget` | The child widget. |
| `decorated` | boolean | Whether the window should have a frame (also known as *decorations*). |
| `default-height` | integer | The default height of the window. |
| `default-widget` | a `widget` | The default widget. |
| `default-width` | integer | The default width of the window. |
| `deletable` | boolean | Whether the window frame should have a close button. |
| `destroy-with-parent` | boolean | If this window should be destroyed when the parent is destroyed. |
| `display` | a GdkDisplay | The display that will display this window. |
| `focus-visible` | boolean | Whether 'focus rectangles' are currently visible in this window. |
| `focus-widget` | a `widget` | The focus widget. |
| `fullscreened` | boolean | Whether the window is fullscreen. |
| `gravity` | one of `:top-left`, `:top`, `:top-right`, `:left`, `:center`, `:right`, … | The gravity to use when resizing the window programmatically. |
| `handle-menubar-accel` | boolean | Whether the window frame should handle <kbd>F10</kbd> for activating menubars. |
| `hide-on-close` | boolean | If this window should be hidden instead of destroyed when the user clicks the close button. |
| `icon-name` | string | Specifies the name of the themed icon to use as the window icon. |
| `is-active` | boolean (read-only) | Whether the toplevel is the currently active window. |
| `maximized` | boolean | Whether the window is maximized. |
| `mnemonics-visible` | boolean | Whether mnemonics are currently visible in this window. |
| `modal` | boolean | If true, the window is modal. |
| `resizable` | boolean | If true, users can resize the window. |
| `startup-id` | string | A write-only property for setting window's startup notification identifier. |
| `suspended` | boolean (read-only) | Whether the window is suspended. |
| `title` | string | The title of the window. |
| `titlebar` | a `widget` | The titlebar widget. |
| `transient-for` | a `window` | The transient parent of the window. |

### box

![](../images/ref-box.png)

Arranges its children in a row or a column.

GTK class `GtkBox`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `baseline-child` | integer | The position of the child that determines the baseline. |
| `baseline-position` | one of `:top`, `:center`, `:bottom` | How to position baseline-aligned widgets if extra space is available. |
| `homogeneous` | boolean | Whether the children should all be the same size. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `spacing` | integer | The amount of space between children. |

### grid

![](../images/ref-grid.png)

Arranges its children in rows and columns; children take :column, :row, :width and :height.

GTK class `GtkGrid`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `baseline-row` | integer | The row to align to the baseline when valign is using baseline alignment. |
| `column-homogeneous` | boolean | If true, the columns are all the same width. |
| `column-spacing` | integer | The amount of space between two consecutive columns. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `row-homogeneous` | boolean | If true, the rows are all the same height. |
| `row-spacing` | integer | The amount of space between two consecutive rows. |

### scrolled

![](../images/ref-scrolled.png)

Shows part of its one child, with scroll bars.

GTK class `GtkScrolledWindow`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `child` | a `widget` | The child widget. |
| `hadjustment` | a GtkAdjustment | The `GtkAdjustment` for the horizontal position. |
| `has-frame` | boolean | Whether to draw a frame around the contents. |
| `hscrollbar-policy` | one of `:always`, `:automatic`, `:never`, `:external` | When the horizontal scrollbar is displayed. |
| `kinetic-scrolling` | boolean | Whether kinetic scrolling is enabled or not. |
| `max-content-height` | integer | The maximum content height of @scrolled_window. |
| `max-content-width` | integer | The maximum content width of @scrolled_window. |
| `min-content-height` | integer | The minimum content height of @scrolled_window. |
| `min-content-width` | integer | The minimum content width of @scrolled_window. |
| `overlay-scrolling` | boolean | Whether overlay scrolling is enabled or not. |
| `propagate-natural-height` | boolean | Whether the natural height of the child should be calculated and propagated through the scrolled window’s requested natural height. |
| `propagate-natural-width` | boolean | Whether the natural width of the child should be calculated and propagated through the scrolled window’s requested natural width. |
| `vadjustment` | a GtkAdjustment | The `GtkAdjustment` for the vertical position. |
| `vscrollbar-policy` | one of `:always`, `:automatic`, `:never`, `:external` | When the vertical scrollbar is displayed. |
| `window-placement` | one of `:top-left`, `:bottom-left`, `:top-right`, `:bottom-right` | Where the contents are located with respect to the scrollbars. |

### frame

![](../images/ref-frame.png)

Draws a frame around its one child, with an optional label.

GTK class `GtkFrame`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `child` | a `widget` | The child widget. |
| `label` | string | Text of the frame's label. |
| `label-widget` | a `widget` | Widget to display in place of the usual frame label. |
| `label-xalign` | number | The horizontal alignment of the label. |

### paned

![](../images/ref-paned.png)

Two children side by side, or one above the other, with a handle between them that the user drags.

GTK class `GtkPaned`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `end-child` | a `widget` | The second child. |
| `max-position` | integer (read-only) | The largest possible value for the `position` property. |
| `min-position` | integer (read-only) | The smallest possible value for the `position` property. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `paned-position` | integer | Position of the separator in pixels, from the left/top. |
| `position-set` | boolean | Whether the `position` property has been set. |
| `resize-end-child` | boolean | Determines whether the second child expands and shrinks along with the paned widget. |
| `resize-start-child` | boolean | Determines whether the first child expands and shrinks along with the paned widget. |
| `shrink-end-child` | boolean | Determines whether the second child can be made smaller than its requisition. |
| `shrink-start-child` | boolean | Determines whether the first child can be made smaller than its requisition. |
| `start-child` | a `widget` | The first child. |
| `wide-handle` | boolean | Whether the `GtkPaned` should provide a stronger visual separation. |

### notebook

![](../images/ref-notebook.png)

Pages with tabs; each child is a page, with its tab text given as :tab.

GTK class `GtkNotebook`, a kind of [widget](#widget).

Toolkit accessors:

- `current-child` (with `setf`): The child whose tab is shown.
- `tab-label` (with `setf`): The text on CHILD's tab in NOTEBOOK.

| Event | Generic function | Event data |
|---|---|---|
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `enable-popup` | boolean | If true, pressing the right mouse button on the notebook shows a page switching menu. |
| `group-name` | string | Group name for tab drag and drop. |
| `page` | integer | The index of the current page. |
| `pages` | a GListModel (read-only) | A selection model with the pages. |
| `scrollable` | boolean | If true, scroll arrows are added if there are too many pages to fit. |
| `show-border` | boolean | Whether the border should be shown. |
| `show-tabs` | boolean | Whether tabs should be shown. |
| `tab-pos` | one of `:left`, `:right`, `:top`, `:bottom` | Which side of the notebook holds the tabs. |

### expander

![](../images/ref-expander.png)

Shows or hides its one child when its title is clicked.

GTK class `GtkExpander`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-toggle` | `toggled` |  |

| Property | Type | Description |
|---|---|---|
| `child` | a `widget` | The child widget. |
| `expanded` | boolean | Whether the expander has been opened to reveal the child. |
| `label` | string | The text of the expanders label. |
| `label-widget` | a `widget` | A widget to display instead of the usual expander label. |
| `resize-toplevel` | boolean | When this property is true, the expander will resize the toplevel widget containing the expander upon expanding and collapsing. |
| `use-markup` | boolean | Whether the text in the label is Pango markup. |
| `use-underline` | boolean | Whether an underline in the text indicates a mnemonic. |

### header-bar

![](../images/ref-header-bar.png)

A title bar for a window, with widgets at its start and end; give it as (:header-bar ...) in define-window.

GTK class `GtkHeaderBar`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `decoration-layout` | string | The decoration layout for buttons. |
| `show-title-buttons` | boolean | Whether to show title buttons like close, minimize, maximize. |
| `title-widget` | a `widget` | The title widget to display. |
| `use-native-controls` | boolean | Whether to show platform native close/minimize/maximize buttons. |

## Controls

### button

![](../images/ref-button.png)

A push button.

GTK class `GtkButton`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-click` | `clicked` |  |

| Property | Type | Description |
|---|---|---|
| `action-name` | string | The name of the action with which this widget should be associated. |
| `can-shrink` | boolean | Whether the size of the button can be made smaller than the natural size of its contents. |
| `child` | a `widget` | The child widget. |
| `has-frame` | boolean | Whether the button has a frame. |
| `icon-name` | string | The name of the icon used to automatically populate the button. |
| `label` | string | Text of the label inside the button, if the button contains a label widget. |
| `use-underline` | boolean | If set, an underline in the text indicates that the following character is to be used as mnemonic. |

### toggle-button

![](../images/ref-toggle-button.png)

A button that stays pressed until clicked again.

GTK class `GtkToggleButton`, a kind of [button](#button).

| Event | Generic function | Event data |
|---|---|---|
| `:on-click` | `clicked` |  |
| `:on-toggle` | `toggled` |  |

| Property | Type | Description |
|---|---|---|
| `active` | boolean | If the toggle button should be pressed in. |
| `group` | a `toggle-button` | The toggle button whose group this widget belongs to. |

### check

![](../images/ref-check.png)

A check box.

GTK class `GtkCheckButton`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-toggle` | `toggled` |  |

| Property | Type | Description |
|---|---|---|
| `action-name` | string | The name of the action with which this widget should be associated. |
| `active` | boolean | If the check button is active. |
| `child` | a `widget` | The child widget. |
| `group` | a `check` | The check button whose group this widget belongs to. |
| `inconsistent` | boolean | If the check button is in an “in between” state. |
| `label` | string | Text of the label inside the check button, if it contains a label widget. |
| `use-underline` | boolean | If set, an underline in the text indicates that the following character is to be used as mnemonic. |

### switch

![](../images/ref-switch.png)

An on/off switch.

GTK class `GtkSwitch`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-toggle` | `toggled` |  |

| Property | Type | Description |
|---|---|---|
| `action-name` | string | The name of the action with which this widget should be associated. |
| `active` | boolean | Whether the `GtkSwitch` widget is in its on or off state. |
| `state` | boolean | The backend state that is controlled by the switch. |

### link-button

![](../images/ref-link-button.png)

A button that opens a web address.

GTK class `GtkLinkButton`, a kind of [button](#button).

| Event | Generic function | Event data |
|---|---|---|
| `:on-click` | `clicked` |  |

| Property | Type | Description |
|---|---|---|
| `uri` | string | The URI bound to this button. |
| `visited` | boolean | The 'visited' state of this button. |

### menu-button

![](../images/ref-menu-button.png)

A button that shows a menu.

GTK class `GtkMenuButton`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `active` | boolean | Whether the menu button is active. |
| `always-show-arrow` | boolean | Whether to show a dropdown arrow even when using an icon or a custom child. |
| `can-shrink` | boolean | Whether the size of the button can be made smaller than the natural size of its contents. |
| `child` | a `widget` | The child widget. |
| `direction` | one of `:up`, `:down`, `:left`, `:right`, `:none` | The `GtkArrowType` representing the direction in which the menu or popover will be popped out. |
| `has-frame` | boolean | Whether the button has a frame. |
| `icon-name` | string | The name of the icon used to automatically populate the button. |
| `label` | string | The label for the button. |
| `menu-model` | a GMenuModel | The `GMenuModel` from which the popup will be created. |
| `popover` | a GtkPopover | The `GtkPopover` that will be popped up when the button is clicked. |
| `primary` | boolean | Whether the menu button acts as a primary menu. |
| `use-underline` | boolean | If set an underscore in the text indicates a mnemonic. |

### scale

![](../images/ref-scale.png)

A slider for a number between a minimum and a maximum.

GTK class `GtkScale`, a kind of [range](#range).

| Event | Generic function | Event data |
|---|---|---|
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `digits` | integer | The number of decimal places that are displayed in the value. |
| `draw-value` | boolean | Whether the current value is displayed as a string next to the slider. |
| `has-origin` | boolean | Whether the scale has an origin. |
| `value-pos` | one of `:left`, `:right`, `:top`, `:bottom` | The position in which the current value is displayed. |

### spin

![](../images/ref-spin.png)

An entry for a number, with buttons to change it.

GTK class `GtkSpinButton`, a kind of [widget](#widget).

Toolkit accessors:

- `maximum` (with `setf`): The largest value of a scale or spin button.
- `minimum` (with `setf`): The smallest value of a scale or spin button.
- `step-size` (with `setf`): How much the arrow keys change the value of a scale or spin button.

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` |  |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `activates-default` | boolean | Whether to activate the default widget when the spin button is activated. |
| `adjustment` | a GtkAdjustment | The adjustment that holds the value of the spin button. |
| `climb-rate` | number | The acceleration rate when you hold down a button or key. |
| `cursor-position` | integer (read-only) | The current position of the insertion cursor in chars. |
| `digits` | integer | The number of decimal places to display. |
| `editable` | boolean | Whether the entry contents can be edited. |
| `editing-canceled` | boolean | Indicates whether editing on the cell has been canceled. |
| `enable-undo` | boolean | If undo/redo should be enabled for the editable. |
| `max-width-chars` | integer | The desired maximum width of the entry, in characters. |
| `numeric` | boolean | Whether non-numeric characters should be ignored. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `selection-bound` | integer (read-only) | The position of the opposite end of the selection from the cursor in chars. |
| `snap-to-ticks` | boolean | Whether erroneous values are automatically changed to the spin buttons nearest step increment. |
| `text` | string | The contents of the entry. |
| `update-policy` | one of `:always`, `:if-valid` | Whether the spin button should update always, or only when the value is acceptable. |
| `value` | number | The current value. |
| `width-chars` | integer | Number of characters to leave space for in the entry. |
| `wrap` | boolean | Whether a spin button should wrap upon reaching its limits. |
| `xalign` | number | The horizontal alignment, from 0 (left) to 1 (right). |

### drop-down

![](../images/ref-drop-down.png)

A button that shows a list of choices.

GTK class `GtkDropDown`, a kind of [widget](#widget).

Toolkit accessors:

- `items` (with `setf`): The choices of DROP-DOWN, as a list of strings.
- `selected-text` (with `setf`): The selected choice of DROP-DOWN, or NIL if none is selected.

| Event | Generic function | Event data |
|---|---|---|
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `enable-search` | boolean | Whether to show a search entry in the popup. |
| `expression` | a GtkExpression | An expression to evaluate to obtain strings to match against the search term. |
| `factory` | a GtkListItemFactory | Factory for populating list items. |
| `header-factory` | a GtkListItemFactory | The factory for creating header widgets for the popup. |
| `list-factory` | a GtkListItemFactory | The factory for populating list items in the popup. |
| `model` | a GListModel | Model for the displayed items. |
| `search-match-mode` | one of `:exact`, `:substring`, `:prefix` | The match mode for the search filter. |
| `selected` | integer | The position of the selected item. |
| `selected-item` | a GObject (read-only) | The selected item. |
| `show-arrow` | boolean | Whether to show an arrow within the GtkDropDown widget. |

### calendar

![](../images/ref-calendar.png)

A month calendar, from which the user chooses a day.

GTK class `GtkCalendar`, a kind of [widget](#widget).

Toolkit accessors:

- `date` (with `setf`): The selected day of CALENDAR, as (year month day), with months from 1 to 12.

| Event | Generic function | Event data |
|---|---|---|
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `show-day-names` | boolean | Determines whether day names are displayed. |
| `show-heading` | boolean | Determines whether a heading is displayed. |
| `show-week-numbers` | boolean | Determines whether week numbers are displayed. |

## Text

### label

![](../images/ref-label.png)

Text that the user reads but does not edit.

GTK class `GtkLabel`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `ellipsize` | one of `:none`, `:start`, `:middle`, `:end` | The preferred place to ellipsize the string, if the label does not have enough room to display the entire string. |
| `extra-menu` | a GMenuModel | A menu model whose contents will be appended to the context menu. |
| `justify` | one of `:left`, `:right`, `:center`, `:fill` | The alignment of the lines in the text of the label, relative to each other. |
| `label` | string | The contents of the label. |
| `lines` | integer | The number of lines to which an ellipsized, wrapping label should display before it gets ellipsized. |
| `max-width-chars` | integer | The desired maximum width of the label, in characters. |
| `mnemonic-keyval` | integer (read-only) | The mnemonic accelerator key for the label. |
| `mnemonic-widget` | a `widget` | The widget to be activated when the labels mnemonic key is pressed. |
| `natural-wrap-mode` | one of `:inherit`, `:none`, `:word` | Select the line wrapping for the natural size request. |
| `selectable` | boolean | Whether the label text can be selected with the mouse. |
| `single-line-mode` | boolean | Whether the label is in single line mode. |
| `use-markup` | boolean | True if the text of the label includes Pango markup. |
| `use-underline` | boolean | True if the text of the label indicates a mnemonic with an `_` before the mnemonic character. |
| `width-chars` | integer | The desired width of the label, in characters. |
| `wrap` | boolean | True if the label text will wrap if it gets too wide. |
| `wrap-mode` | one of `:word`, `:char`, `:word-char`, `:none` | Controls how the line wrapping is done. |
| `xalign` | number | The horizontal alignment of the label text inside its size allocation. |
| `yalign` | number | The vertical alignment of the label text inside its size allocation. |

### entry

![](../images/ref-entry.png)

A one-line text field.

GTK class `GtkEntry`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` |  |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `activates-default` | boolean | Whether to activate the default widget when Enter is pressed. |
| `buffer` | a GtkEntryBuffer | The buffer object which actually stores the text. |
| `cursor-position` | integer (read-only) | The current position of the insertion cursor in chars. |
| `editable` | boolean | Whether the entry contents can be edited. |
| `editing-canceled` | boolean | Indicates whether editing on the cell has been canceled. |
| `enable-emoji-completion` | boolean | Whether to suggest Emoji replacements for :-delimited names like `:heart:`. |
| `enable-undo` | boolean | If undo/redo should be enabled for the editable. |
| `extra-menu` | a GMenuModel | A menu model whose contents will be appended to the context menu. |
| `has-frame` | boolean | Whether the entry should draw a frame. |
| `im-module` | string | Which IM (input method) module should be used for this entry. |
| `input-hints` | a list of `:none`, `:spellcheck`, `:no-spellcheck`, `:word-completion`, `:lowercase`, `:uppercase-chars`, … | Additional hints that allow input methods to fine-tune their behavior. |
| `input-purpose` | one of `:free-form`, `:alpha`, `:digits`, `:number`, `:phone`, `:url`, … | The purpose of this text field. |
| `invisible-char` | integer | The character to use when masking entry contents (“password mode”). |
| `invisible-char-set` | boolean | Whether the invisible char has been set for the `GtkEntry`. |
| `max-length` | integer | Maximum number of characters for this entry. |
| `max-width-chars` | integer | The desired maximum width of the entry, in characters. |
| `menu-entry-icon-primary-text` | string | Text for an item in the context menu to activate the primary icon action. |
| `menu-entry-icon-secondary-text` | string | Text for an item in the context menu to activate the secondary icon action. |
| `overwrite-mode` | boolean | If text is overwritten when typing in the `GtkEntry`. |
| `placeholder-text` | string | The text that will be displayed in the `GtkEntry` when it is empty and unfocused. |
| `primary-icon-activatable` | boolean | Whether the primary icon is activatable. |
| `primary-icon-gicon` | a GIcon | The `GIcon` to use for the primary icon for the entry. |
| `primary-icon-name` | string | The icon name to use for the primary icon for the entry. |
| `primary-icon-paintable` | a GdkPaintable | A `GdkPaintable` to use as the primary icon for the entry. |
| `primary-icon-sensitive` | boolean | Whether the primary icon is sensitive. |
| `primary-icon-storage-type` | one of `:empty`, `:icon-name`, `:gicon`, `:paintable` (read-only) | The representation which is used for the primary icon of the entry. |
| `primary-icon-tooltip-markup` | string | The contents of the tooltip on the primary icon, with markup. |
| `primary-icon-tooltip-text` | string | The contents of the tooltip on the primary icon. |
| `progress-fraction` | number | The current fraction of the task that's been completed. |
| `progress-pulse-step` | number | The fraction of total entry width to move the progress bouncing block for each pulse. |
| `scroll-offset` | integer (read-only) | Number of pixels of the entry scrolled off the screen to the left. |
| `secondary-icon-activatable` | boolean | Whether the secondary icon is activatable. |
| `secondary-icon-gicon` | a GIcon | The `GIcon` to use for the secondary icon for the entry. |
| `secondary-icon-name` | string | The icon name to use for the secondary icon for the entry. |
| `secondary-icon-paintable` | a GdkPaintable | A `GdkPaintable` to use as the secondary icon for the entry. |
| `secondary-icon-sensitive` | boolean | Whether the secondary icon is sensitive. |
| `secondary-icon-storage-type` | one of `:empty`, `:icon-name`, `:gicon`, `:paintable` (read-only) | The representation which is used for the secondary icon of the entry. |
| `secondary-icon-tooltip-markup` | string | The contents of the tooltip on the secondary icon, with markup. |
| `secondary-icon-tooltip-text` | string | The contents of the tooltip on the secondary icon. |
| `selection-bound` | integer (read-only) | The position of the opposite end of the selection from the cursor in chars. |
| `show-emoji-icon` | boolean | Whether the entry will show an Emoji icon in the secondary icon position to open the Emoji chooser. |
| `text` | string | The contents of the entry. |
| `text-length` | integer (read-only) | The length of the text in the `GtkEntry`. |
| `truncate-multiline` | boolean | When true, pasted multi-line text is truncated to the first line. |
| `visibility` | boolean | Whether the entry should show the “invisible char” instead of the actual text (“password mode”). |
| `width-chars` | integer | Number of characters to leave space for in the entry. |
| `xalign` | number | The horizontal alignment, from 0 (left) to 1 (right). |

### search-entry

![](../images/ref-search-entry.png)

A text field for searching, which reports changes after a short pause.

GTK class `GtkSearchEntry`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` |  |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `activates-default` | boolean | Whether to activate the default widget when Enter is pressed. |
| `cursor-position` | integer (read-only) | The current position of the insertion cursor in chars. |
| `editable` | boolean | Whether the entry contents can be edited. |
| `enable-undo` | boolean | If undo/redo should be enabled for the editable. |
| `input-hints` | a list of `:none`, `:spellcheck`, `:no-spellcheck`, `:word-completion`, `:lowercase`, `:uppercase-chars`, … | The hints about input for the `GtkSearchEntry` used to alter the behaviour of input methods. |
| `input-purpose` | one of `:free-form`, `:alpha`, `:digits`, `:number`, `:phone`, `:url`, … | The purpose for the `GtkSearchEntry` input used to alter the behaviour of input methods. |
| `key-capture-widget` | a `widget` | The widget that the entry will use to capture key events. |
| `max-width-chars` | integer | The desired maximum width of the entry, in characters. |
| `placeholder-text` | string | The text that will be displayed in the `GtkSearchEntry` when it is empty and unfocused. |
| `search-delay` | integer | The delay in milliseconds from last keypress to the search changed signal. |
| `selection-bound` | integer (read-only) | The position of the opposite end of the selection from the cursor in chars. |
| `text` | string | The contents of the entry. |
| `width-chars` | integer | Number of characters to leave space for in the entry. |
| `xalign` | number | The horizontal alignment, from 0 (left) to 1 (right). |

### password-entry

![](../images/ref-password-entry.png)

A text field that hides what is typed.

GTK class `GtkPasswordEntry`, a kind of [widget](#widget).

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` |  |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `activates-default` | boolean | Whether to activate the default widget when Enter is pressed. |
| `cursor-position` | integer (read-only) | The current position of the insertion cursor in chars. |
| `editable` | boolean | Whether the entry contents can be edited. |
| `enable-undo` | boolean | If undo/redo should be enabled for the editable. |
| `extra-menu` | a GMenuModel | A menu model whose contents will be appended to the context menu. |
| `max-width-chars` | integer | The desired maximum width of the entry, in characters. |
| `placeholder-text` | string | The text that will be displayed in the `GtkPasswordEntry` when it is empty and unfocused. |
| `selection-bound` | integer (read-only) | The position of the opposite end of the selection from the cursor in chars. |
| `show-peek-icon` | boolean | Whether to show an icon for revealing the content. |
| `text` | string | The contents of the entry. |
| `width-chars` | integer | Number of characters to leave space for in the entry. |
| `xalign` | number | The horizontal alignment, from 0 (left) to 1 (right). |

### text-view

![](../images/ref-text-view.png)

A text field of several lines.

GTK class `GtkTextView`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `accepts-tab` | boolean | Whether Tab will result in a tab character being entered. |
| `bottom-margin` | integer | The bottom margin for text in the text view. |
| `buffer` | a GtkTextBuffer | The buffer which is displayed. |
| `cursor-visible` | boolean | If the insertion cursor is shown. |
| `editable` | boolean | Whether the text can be modified by the user. |
| `extra-menu` | a GMenuModel | A menu model whose contents will be appended to the context menu. |
| `hadjustment` | a GtkAdjustment | Horizontal `GtkAdjustment` of the scrollable widget. |
| `hscroll-policy` | one of `:minimum`, `:natural` | Determines when horizontal scrolling should start. |
| `im-module` | string | Which IM (input method) module should be used for this text_view. |
| `indent` | integer | Amount to indent the paragraph, in pixels. |
| `input-hints` | a list of `:none`, `:spellcheck`, `:no-spellcheck`, `:word-completion`, `:lowercase`, `:uppercase-chars`, … | Additional hints (beyond `input-purpose`) that allow input methods to fine-tune their behaviour. |
| `input-purpose` | one of `:free-form`, `:alpha`, `:digits`, `:number`, `:phone`, `:url`, … | The purpose of this text field. |
| `justification` | one of `:left`, `:right`, `:center`, `:fill` | Left, right, or center justification. |
| `left-margin` | integer | The default left margin for text in the text view. |
| `monospace` | boolean | Whether text should be displayed in a monospace font. |
| `pixels-above-lines` | integer | Pixels of blank space above paragraphs. |
| `pixels-below-lines` | integer | Pixels of blank space below paragraphs. |
| `pixels-inside-wrap` | integer | Pixels of blank space between wrapped lines in a paragraph. |
| `right-margin` | integer | The default right margin for text in the text view. |
| `text-view-overwrite` | boolean | Whether entered text overwrites existing contents. |
| `top-margin` | integer | The top margin for text in the text view. |
| `vadjustment` | a GtkAdjustment | Vertical `GtkAdjustment` of the scrollable widget. |
| `vscroll-policy` | one of `:minimum`, `:natural` | Determines when vertical scrolling should start. |
| `wrap-mode` | one of `:none`, `:char`, `:word`, `:word-char` | Whether to wrap lines never, at word boundaries, or at character boundaries. |

## Lists and tables

### list-view

![](../images/ref-list-view.png)

A long list of strings, which GTK fills only as far as it is visible.

GTK class `GtkListView`, a kind of [list-base](#list-base).

Toolkit accessors:

- `items` (with `setf`): The choices of DROP-DOWN, as a list of strings.
- `selected-text` (with `setf`): The selected choice of DROP-DOWN, or NIL if none is selected.

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` | `position` |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `enable-rubberband` | boolean | Allow rubberband selection. |
| `factory` | a GtkListItemFactory | Factory for populating list items. |
| `header-factory` | a GtkListItemFactory | Factory for creating header widgets. |
| `model` | a GtkSelectionModel | Model for the items displayed. |
| `show-separators` | boolean | Show separators between rows. |
| `single-click-activate` | boolean | Activate rows on single click and select them on hover. |
| `tab-behavior` | one of `:all`, `:item`, `:cell` | Behavior of the <kbd>Tab</kbd> key |

### list-box

![](../images/ref-list-box.png)

A list whose rows are ordinary widgets, for up to a few hundred rows.

GTK class `GtkListBox`, a kind of [widget](#widget).

Toolkit accessors:

- `selected-child` (with `setf`): The child of LIST-BOX whose row is selected, or NIL.
- `selected-children`: The children of LIST-BOX whose rows are selected, in order: with :SELECTION-MODE :MULTIPLE there can be several.

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` | `position`, `child` |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `accept-unpaired-release` | boolean | Whether to accept unpaired release events. |
| `activate-on-single-click` | boolean | Determines whether children can be activated with a single click, or require a double-click. |
| `selection-mode` | one of `:none`, `:single`, `:browse`, `:multiple` | The selection mode used by the list box. |
| `show-separators` | boolean | Whether to show separators between rows. |
| `tab-behavior` | one of `:all`, `:item`, `:cell` | Behavior of the <kbd>Tab</kbd> key |

### column-view

![](../images/ref-column-view.png)

A table of rows and sortable columns.

GTK class `GtkColumnView`, a kind of [widget](#widget).

Toolkit accessors:

- `add-row`: Add ROW, a list of values, to VIEW.
- `cell` (with `setf`): The value in COLUMN of the row at INDEX.
- `row-at`: The row of VIEW at INDEX in ROWS.
- `rows` (with `setf`): The rows of VIEW, each a list of values, in the order they were given (not as sorted on screen).
- `selected-row`: The selected row of VIEW, or NIL.
- `sort-by`: Sort VIEW by COLUMN (an index), in DIRECTION :ASCENDING or :DESCENDING, as a click on the column's title does.

| Event | Generic function | Event data |
|---|---|---|
| `:on-activate` | `activated` | `position`, `row` |
| `:on-change` | `changed` |  |

| Property | Type | Description |
|---|---|---|
| `columns` | a GListModel (read-only) | The list of columns. |
| `enable-rubberband` | boolean | Allow rubberband selection. |
| `hadjustment` | a GtkAdjustment | Horizontal `GtkAdjustment` of the scrollable widget. |
| `header-factory` | a GtkListItemFactory | Factory for creating header widgets. |
| `hscroll-policy` | one of `:minimum`, `:natural` | Determines when horizontal scrolling should start. |
| `model` | a GtkSelectionModel | Model for the items displayed. |
| `reorderable` | boolean | Whether columns are reorderable. |
| `row-factory` | a GtkListItemFactory | The factory used for configuring rows. |
| `show-column-separators` | boolean | Show separators between columns. |
| `show-row-separators` | boolean | Show separators between rows. |
| `single-click-activate` | boolean | Activate rows on single click and select them on hover. |
| `sorter` | a GtkSorter (read-only) | Sorter with the sorting choices of the user. |
| `tab-behavior` | one of `:all`, `:item`, `:cell` | Behavior of the <kbd>Tab</kbd> key |
| `vadjustment` | a GtkAdjustment | Vertical `GtkAdjustment` of the scrollable widget. |
| `vscroll-policy` | one of `:minimum`, `:natural` | Determines when vertical scrolling should start. |

## Display

### image

![](../images/ref-image.png)

An icon, or a small image from a file.

GTK class `GtkImage`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `file` | string | A path to the file to display. |
| `gicon` | a GIcon | The `GIcon` displayed in the GtkImage. |
| `icon-name` | string | The name of the icon in the icon theme. |
| `icon-size` | one of `:inherit`, `:normal`, `:large` | The symbolic size to display icons at. |
| `paintable` | a GdkPaintable | The `GdkPaintable` to display. |
| `pixel-size` | integer | The size in pixels to display icons at. |
| `resource` | string | A path to a resource file to display. |
| `storage-type` | one of `:empty`, `:icon-name`, `:gicon`, `:paintable` (read-only) | The representation being used for image data. |
| `use-fallback` | boolean | Whether the icon displayed in the `GtkImage` will use standard icon names fallback. |

### picture

An image from a file, shown at a size that fits.

GTK class `GtkPicture`, a kind of [widget](#widget).

Toolkit accessors:

- `filename` (with `setf`): The image file PICTURE shows, or NIL.

| Property | Type | Description |
|---|---|---|
| `alternative-text` | string | The alternative textual description for the picture. |
| `can-shrink` | boolean | If the `GtkPicture` can be made smaller than the natural size of its contents. |
| `content-fit` | one of `:fill`, `:contain`, `:cover`, `:scale-down` | How the content should be resized to fit inside the `GtkPicture`. |
| `file` | a GFile | The `GFile` that is displayed or NIL if none. |
| `isolate-contents` | boolean | If the rendering of the contents is isolated from the rest of the widget tree. |
| `paintable` | a GdkPaintable | The `GdkPaintable` to be displayed by this `GtkPicture`. |

### progress

![](../images/ref-progress.png)

A bar that shows how far an operation is.

GTK class `GtkProgressBar`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `ellipsize` | one of `:none`, `:start`, `:middle`, `:end` | The preferred place to ellipsize the string. |
| `fraction` | number | The fraction of total work that has been completed. |
| `inverted` | boolean | Invert the direction in which the progress bar grows. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `pulse-step` | number | The fraction of total progress to move the bounding block when pulsed. |
| `show-text` | boolean | Sets whether the progress bar will show a text in addition to the bar itself. |
| `text` | string | Text to be displayed in the progress bar. |

### level-bar

![](../images/ref-level-bar.png)

A bar that shows a level, like a battery charge.

GTK class `GtkLevelBar`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `inverted` | boolean | Whether the `GtkLeveBar` is inverted. |
| `max-value` | number | Determines the maximum value of the interval that can be displayed by the bar. |
| `min-value` | number | Determines the minimum value of the interval that can be displayed by the bar. |
| `mode` | one of `:continuous`, `:discrete` | Determines the way `GtkLevelBar` interprets the value properties to draw the level fill area. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `value` | number | Determines the currently filled value of the level bar. |

### spinner

![](../images/ref-spinner.png)

An animation that shows that something is going on.

GTK class `GtkSpinner`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `spinning` | boolean | Whether the spinner is spinning |

### separator

![](../images/ref-separator.png)

A line between widgets.

GTK class `GtkSeparator`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |

## Menus

### menu-bar

![](../images/ref-menu-bar.png)

A menu bar; its menus are given as :menu, see the menu function.

GTK class `GtkPopoverMenuBar`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `menu-model` | a GMenuModel | The `GMenuModel` from which the menu bar is created. |

## Base classes

### widget

The base class of all widgets. Its properties, like margins and alignment, apply to every widget.

GTK class `GtkWidget`.

| Event | Generic function | Event data |
|---|---|---|
| `:on-press` | `pointer-pressed` | `x`, `y`, `button`, `modifiers` |
| `:on-release` | `pointer-released` | `x`, `y`, `button`, `modifiers` |
| `:on-motion` | `pointer-moved` | `x`, `y`, `modifiers` |
| `:on-scroll` | `pointer-scrolled` | `direction`, `modifiers` |
| `:on-key` | `key-pressed` | `key`, `keyval`, `modifiers` |

| Property | Type | Description |
|---|---|---|
| `accessible-role` | one of `:alert`, `:alert-dialog`, `:banner`, `:button`, `:caption`, `:cell`, … | The accessible role of the given `GtkAccessible` implementation. |
| `can-focus` | boolean | Whether the widget or any of its descendents can accept the input focus. |
| `can-target` | boolean | Whether the widget can receive pointer events. |
| `css-name` | string (initarg only) | The name of this widget in the CSS tree. |
| `cursor` | a GdkCursor | The cursor used by @widget. |
| `focus-on-click` | boolean | Whether the widget should grab focus when it is clicked with the mouse. |
| `focusable` | boolean | Whether this widget itself will accept the input focus. |
| `halign` | one of `:fill`, `:start`, `:end`, `:center`, `:baseline-fill`, `:baseline`, … | How to distribute horizontal space if widget gets extra space. |
| `has-default` | boolean (read-only) | Whether the widget is the default widget. |
| `has-focus` | boolean (read-only) | Whether the widget has the input focus. |
| `has-tooltip` | boolean | Enables or disables the emission of the `:query-tooltip` signal on @widget. |
| `height-request` | integer | Overrides for height request of the widget. |
| `hexpand` | boolean | Whether to expand horizontally. |
| `hexpand-set` | boolean | Whether to use the `hexpand` property. |
| `layout-manager` | a GtkLayoutManager | The `GtkLayoutManager` instance to use to compute the preferred size of the widget, and allocate its children. |
| `limit-events` | boolean | Makes this widget act like a modal dialog, with respect to event delivery. |
| `margin-bottom` | integer | Margin on bottom side of widget. |
| `margin-end` | integer | Margin on end of widget, horizontally. |
| `margin-start` | integer | Margin on start of widget, horizontally. |
| `margin-top` | integer | Margin on top side of widget. |
| `opacity` | number | The requested opacity of the widget. |
| `overflow` | one of `:visible`, `:hidden` | How content outside the widget's content area is treated. |
| `parent` | a `widget` (read-only) | The parent widget of this widget. |
| `receives-default` | boolean | Whether the widget will receive the default action when it is focused. |
| `root` | a GtkRoot (read-only) | The `GtkRoot` widget of the widget tree containing this widget. |
| `scale-factor` | integer (read-only) | The scale factor of the widget. |
| `sensitive` | boolean | Whether the widget responds to input. |
| `tooltip-markup` | string | Sets the text of tooltip to be the given string, which is marked up with Pango markup. |
| `tooltip-text` | string | Sets the text of tooltip to be the given string. |
| `valign` | one of `:fill`, `:start`, `:end`, `:center`, `:baseline-fill`, `:baseline`, … | How to distribute vertical space if widget gets extra space. |
| `vexpand` | boolean | Whether to expand vertically. |
| `vexpand-set` | boolean | Whether to use the `vexpand` property. |
| `visible` | boolean | Whether the widget is visible. |
| `widget-name` | string | The name of the widget. |
| `width-request` | integer | Overrides for width request of the widget. |

### range

The base class of scale and spin, with a value between a minimum and a maximum.

GTK class `GtkRange`, a kind of [widget](#widget).

Toolkit accessors:

- `maximum` (with `setf`): The largest value of a scale or spin button.
- `minimum` (with `setf`): The smallest value of a scale or spin button.
- `step-size` (with `setf`): How much the arrow keys change the value of a scale or spin button.

| Property | Type | Description |
|---|---|---|
| `adjustment` | a GtkAdjustment | The adjustment that is controlled by the range. |
| `fill-level` | number | The fill level (e.g. |
| `inverted` | boolean | If true, the direction in which the slider moves is inverted. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the orientable. |
| `restrict-to-fill-level` | boolean | Controls whether slider movement is restricted to an upper boundary set by the fill level. |
| `round-digits` | integer | The number of digits to round the value to when it changes. |
| `show-fill-level` | boolean | Controls whether fill level indicator graphics are displayed on the trough. |

### list-base

The base class of list-view.

GTK class `GtkListBase`, a kind of [widget](#widget).

| Property | Type | Description |
|---|---|---|
| `hadjustment` | a GtkAdjustment | Horizontal `GtkAdjustment` of the scrollable widget. |
| `hscroll-policy` | one of `:minimum`, `:natural` | Determines when horizontal scrolling should start. |
| `orientation` | one of `:horizontal`, `:vertical` | The orientation of the list. |
| `vadjustment` | a GtkAdjustment | Vertical `GtkAdjustment` of the scrollable widget. |
| `vscroll-policy` | one of `:minimum`, `:natural` | Determines when vertical scrolling should start. |
