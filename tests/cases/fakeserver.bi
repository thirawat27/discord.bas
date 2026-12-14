' A small HTTP server for the network tests, run as a second copy of the test
' program (FsStart starts it): it plays the API of the service on 127.0.0.1.
' fakeserver.bm holds its SUBs.
DIM SHARED fsHost AS LONG, fsConn(1 TO 16) AS LONG, fsBuf(1 TO 16) AS STRING, fsCur AS LONG
DIM SHARED fsMethod AS STRING, fsPath AS STRING, fsHead AS STRING, fsBody AS STRING, fsBorn AS DOUBLE
