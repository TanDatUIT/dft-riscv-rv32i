# Case-analysis overlay for Functional/Capture Mode in Innovus MMMC
# Prevents Innovus from optimizing Q->SI scan paths at 100 MHz functional clock
set_case_analysis 0 [get_ports SE]
if {[sizeof_collection [get_ports -quiet test_mode]] > 0} {
    set_case_analysis 0 [get_ports test_mode]
}
