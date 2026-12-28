# Operating systems

## 🖥️ What an Operating System Does

An operating system sits between programs and hardware. It has two jobs: it gives programs clean abstractions (files, processes, sockets) and it shares the hardware fairly and safely.

## 🔐 User Mode and Kernel Mode

The CPU has at least two modes. In user mode privileged instructions are forbidden; in kernel mode everything is allowed. A program cannot switch by itself: it must trap into the kernel.

## 📞 System Calls

A system call is the only door into the kernel. The program puts a number and the arguments in registers and executes a trap; the kernel checks them, does the work and returns.

### Cost of a system call

Hundreds of cycles: registers saved, caches and TLB partly cold. That is why libraries buffer small writes.

## ⚙️ The Process Abstraction

A process is a running program: address space, registers, open files. The kernel keeps all of it in the process control block.

## 🔁 Process States

Running, ready, blocked. Only the scheduler moves a process between ready and running; an I/O request blocks it, the interrupt at the end makes it ready again.

## 👶 fork and exec

fork copies the caller, exec replaces the program in the same process. Splitting them lets the shell change the files of the child before running the program.

### Example

`ls > out.txt`: the shell forks, the child closes standard output, opens out.txt and then calls exec.

### Copy on write

fork copies only the page tables. A page is really copied at the first write.

## 🔀 Context Switch

The kernel saves the registers of one process and restores those of another. The direct cost is a few microseconds; the indirect one, cold caches, is often larger.

## 🧵 Threads

Threads of one process share the address space but each has its own stack and registers. Creating one costs much less than creating a process.

### User threads vs kernel threads

User threads switch without the kernel, but one blocking call stops them all. Kernel threads do not have this problem.

## 📅 CPU Scheduling

The scheduler decides which ready process runs next. The goals conflict: turnaround time, response time, fairness.

## 🚶 First Come First Served

Simple, no preemption. A long job at the head makes everybody wait: the convoy effect.

## ⏱️ Shortest Job First

Optimal for average turnaround if all jobs arrive together, but it needs to know the length of the jobs in advance, and long jobs may starve.

## 🎡 Round Robin

Each process runs for a time slice, then goes to the back. Good response time, bad turnaround. If the slice is too short the context switches eat the CPU.

### Example

Three jobs of 5 s with a 1 s slice: average response 1 s, average turnaround 14 s. With SJF: 5 s and 10 s.

## 🪜 Multi-Level Feedback Queue

Several queues with different priorities. A process that uses its whole slice goes down, one that gives up the CPU stays up: the scheduler learns who is interactive without being told.

### Priority boost

Every so often everybody goes back to the top queue, so nobody starves.

## ⚠️ Race Conditions

Two threads that do counter++ together may lose an increment, because it is three instructions: load, add, store. The result depends on who is interrupted and when.

## 🚪 Critical Sections

The piece of code that touches shared data. We need mutual exclusion, progress and bounded waiting.

## 🔒 Locks

A lock makes a critical section atomic. It is built on a hardware instruction such as test-and-set or compare-and-swap.

### Spin or sleep

Spinning wastes CPU but avoids a context switch: it pays only if the wait is shorter than two switches.

## 🚦 Semaphores

An integer with two operations: wait decrements and may block, post increments and may wake. Starting at 1 it is a lock, starting at 0 it orders two threads.

## 📦 Producer and Consumer

A bounded buffer needs three semaphores: empty = N, full = 0, mutex = 1. Taking mutex before empty leads to deadlock.

## 🕸️ Deadlock

Two threads wait for each other forever. It takes four conditions together: mutual exclusion, hold and wait, no preemption, circular wait.

## 🧠 Address Spaces

Each process sees its own memory from 0 to the maximum: code, heap that grows up, stack that grows down. Addresses are virtual and the hardware translates every one.

## 📏 Base and Bounds

Two registers: physical = virtual + base, and an error if it exceeds bounds. Very fast, but the space between heap and stack is wasted (internal fragmentation).

## ✂️ Segmentation

One base and bounds pair for each segment. No waste inside, but free memory breaks into holes of different sizes: external fragmentation.

## 📄 Paging

Memory is cut into pages of the same size, usually 4 KB. Any page fits in any frame, so there is no external fragmentation. The page table maps page to frame.

### Size of a page table

32-bit addresses, 4 KB pages, 4 bytes per entry: $2^{20}$ entries, 4 MB for each process.

## ⚡ TLB

A small cache of translations inside the CPU. Without it every access to memory would become two. With 99% of hits paging costs almost nothing.

## 🌳 Multi-Level Page Tables

The page table is itself cut into pages, and those that are all empty are not allocated. It saves memory and costs one more access on a TLB miss.

## 💾 Swapping and Page Faults

If the page is on disk the present bit is 0: the hardware raises a page fault, the kernel reads the page, updates the table and runs the instruction again.

## ♻️ Page Replacement

When memory is full a page must go. The optimal choice is the one used furthest in the future; LRU approximates it by looking at the past.

### Clock algorithm

LRU is too expensive to do exactly: a reference bit for each page and a hand that turns give almost the same result.

### Thrashing

If the working sets do not fit in memory the machine only moves pages. The cure is to run fewer processes.

## 🛟 Preventing Deadlock

Break one of the four conditions: the usual way is to take the locks always in the same order, which makes the circular wait impossible.

## 🗂️ Files and Directories

A file is an array of bytes with a number, the inode. A directory is a list of pairs name and inode number.

## 🧾 Inodes

The inode holds size, permissions and pointers to the blocks: some direct, then indirect ones for large files. The name is not in the inode.

## 🩹 Crash Consistency

Appending one block changes three structures: data, inode, bitmap. If the power goes off halfway the file system is inconsistent.

## 📝 Journaling

Before touching the structures the file system writes what it is about to do in a log. After a crash it replays the log, in seconds, instead of checking the whole disk.

## 📌 Exam Tips

Typical questions: compute turnaround and response time, size of a page table, find the race condition, say which of the four conditions is broken.
