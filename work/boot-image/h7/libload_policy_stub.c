/* libload_policy_stub.c - replaces H7's libload_policy.z.so.
 * LoadPolicy() pretends SELinux policy loading succeeded (no-op) so that
 * H7 init on the DBY kernel does not take its "Load Security Lable failed!
 * system reboot!" path.  selinuxfs is deliberately NOT mounted.
 */
int LoadPolicy(void) {
    return 0;
}
int SelinuxKmsg(void) {
    return 0;
}
int SetSelinuxKmsgLevel(void) {
    return 0;
}
