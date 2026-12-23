#import "/modern-iaf/manuals/layout/manual.typ": *

#idx("Setup faults")This section helps when the #term("Setup wizard") does not finish. Setup itself is described in @setup.

=== Symptom, cause, what to do <setup-faults-table>

#grid-table(
  (1.2fr, 1.2fr, 1.4fr),
  ([Symptom], [Cause], [What to do]),
  [The first step stops before the wizard's window opens and names Rust or Godot.], [The program is not installed, or the terminal does not find it.], [Install it with your system's package manager (@requirements-programs). Open a new terminal and take the first step again (@setup-start).],
  [On the first page GDAL or curl reads #stp("missing"), and #stp("next") stays greyed.], [The program is not installed.], [Install it with your distribution's package manager, then open setup again (@setup-start).],
  [The first page shows the free disk space with the space that the build needs, and #stp("next") stays greyed.], [The disk has too little free space.], [Free space on the disk (@setup-faults-disk).],
  [#stp("step_mapi2015-fetch") reads #stp("state_failed"). Its reason says that no download arrived.], [The browser did not save the sheets, or saved them into a folder that setup does not know.], [Set the browser to save into your Downloads folder without asking. Then select #stp("retry") and let the browser finish: the sheets already downloaded are kept (@setup-imagery).],
  [The row #stp("step_mapi2015-fetch") is running. Under it: #stp-text("why_ready_made")], [The game's download server does not answer.], [Wait: setup goes on by itself and builds the ground from its sources. To wait for the server instead, select Cancel and open setup again later.],
  [A step reads #stp("state_skipped"). Under it: #stp-text("why_gdal")], [The step needs GDAL and did not find it.], [Install GDAL, then select #stp("retry").],
  [A step reads #stp("state_skipped"). Under it: #stp-text("why_offline")], [The computer is offline, or the source's server does not answer.], [Check the internet connection, then select #stp("retry").],
  [A step reads #stp("state_skipped"). Under it a line starts with "Built, incomplete" and counts sources.], [Some of the step's files could not be downloaded. The step is built without their areas.], [Select #stp("retry") later. It downloads only the missing files and builds the step again.],
  [A step reads #stp("state_failed"). Under it: #stp-text("fail_download")], [The source's server refused the file, sent nothing or did not answer.], [Select #stp("retry") later. The files already downloaded are kept.],
  [A step reads #stp("state_failed"). Under it: #stp-text("fail_checksum")], [The file on the source's server is another one than the file this version of the game knows.], [Install the newest version of the game, then select #stp("retry").],
  [A step reads #stp("state_failed"). Under it: #stp-text("fail_no_write")], [Another program, for example a virus scanner, holds the file, or the data folder cannot be written.], [Wait a few minutes, then select #stp("retry").],
  [A step reads #stp("state_failed"). Under it: #stp-text("fail_disk_full")], [The disk filled up while the step worked.], [Free space on the disk (@setup-faults-disk), then select #stp("retry").],
  [A step reads #stp("state_failed"). The line under it says that the ready-made data is not available and how much space to free.], [The game's download server does not answer, and the disk has too little room to build the data on your computer.], [Free that much space (@setup-faults-disk) and select #stp("retry"). Or select #stp("retry") later, when the server answers: the ready-made data needs much less space.],
  [A step reads #stp("state_failed"). Under it: #stp-text("fail_converter")], [The step ended on another error.], [Select #stp("retry"). When it fails again, select #stp("report_problem") (@crash-page-report).],
  [A step reads #stp("state_failed"), and the status line says that setup stopped.], [The step ended on an error.], [Read the end of the log (@setup-log). Select #stp("install") again: the finished steps are kept.],
  [A step reads #stp("state_blocked").], [A step that it waits for failed or was skipped.], [Solve the other step's fault first, then select #stp("install") again.],
  [A step reads #stp("state_cancelled").], [You cancelled the run.], [Select #stp("install") again (@setup-faults-cancelled).],
  [The #stp("page_done") page says that setup did not finish.], [A required step failed.], [Go #stp("back") to the #stp("page_install") page and look for the step that failed.],
  [The game's #scr("scenery") setting is greyed.], [The optional step #stp("step_sim-scenery") is left out or was skipped.], [Tick the step in setup and select #stp("install") (@setup-leave-out).],
)

=== A step that is skipped or fails <setup-faults-step>

#idx("Setup, skipped step")A skipped step is one that could not run or could not finish; the rest of setup went on. The game flies without an optional step. The status line counts the skipped steps.

+ Read the line under the step's row.
  #then[It names the reason: GDAL is missing, the sources cannot be reached, or the step is built incomplete.]
+ Remove the cause: install GDAL, or connect the computer to the internet.
+ Select #stp("retry") under the row.
  #then[Setup runs again. The steps that finished are up to date and are passed over; the skipped step runs.]

For a step that reads #stp("state_failed"):

+ Read the line under the step's row. It says what went wrong and what to do; the log has the error itself (#stp("show_log")).
+ Do what the line says, then select #stp("retry").
  #then[The finished steps are kept, and the failed step runs again.]

A failed optional step does not hold setup: #stp("next") goes on to the #stp("page_done") page.

When the step fails again in the same way, select #stp("report_problem") beside #stp("retry"). Your browser opens a report with the step, its error and the end of the log filled in (@crash-page-report). The whole log is a file (@setup-log).

=== Too little disk space <setup-faults-disk>

#idx("Disk space, too little")The first page compares the free space with what the build needs.

+ Free space on the disk that holds the game's folder. The sizes are in @requirements-disk.
+ Open setup again (@setup-start).
  #then[The first page shows the new free space, and #stp("next") is alive.]

To lower what setup needs, untick the optional steps on the #stp("page_install") page (@setup-leave-out).

When only the downloaded imagery files do not fit, the first page says how much of them setup reads online straight into the build, and #stp("next") does not wait.

=== A cancelled setup <setup-faults-cancelled>

#idx("Setup, cancelled")A cancelled run loses nothing that was finished. The same holds for a run that ended because the wizard's window was closed or the computer was switched off.

+ Open "Modern IAF — Setup" (@setup-start).
+ Go on to the #stp("page_install") page.
  #then[The finished steps read #stp("state_up_to_date"). The others read #stp("state_will_run").]
+ Select #stp("install").
  #then[The terrain step goes on from its finished parts. Files that were downloaded whole are used as they are.]

=== Running one step again <setup-faults-again>

When a step's data looks wrong in the game although the step is up to date:

+ On the #stp("page_install") page, tick #stp("row_redo") on that step's row.
+ Select #stp("install").
  #then[That step is built again from the downloaded files. The steps that wait for it run after it when their input changed.]

#stp("redo") builds everything again; for the terrain that takes as long as the first build, without the download (@setup-again).
