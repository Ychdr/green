
% 更新时间：2022-10-14
% 编写软件：matlab R2021b
% 更多信息请关注B站：韭霖博士生

function [proj_x ,proj_y, proj_z] = De_sbm(X,Y,Z)

[m,n]=size(X);
s=size(Y,1);
q=size(Z,1);
D=1./X';
E=1./Y';
F=1./Z';
A=[];b=[];
LB=zeros(n+m+s+q,1);UB=[];
ra=zeros(n,1);
w=zeros(n+m+s+q,n);
for i=1:n
f=-[zeros(1,n) D(i,:) E(i,:) F(i,:)];
Aeq=[X eye(m) zeros(m,s+q) 
     Y zeros(s,m) -eye(s) zeros(s,q)
     Z zeros(q,m+s) eye(q)
          ones(1,n) zeros(1,m+s+q) ];
beq=[X(:,i)
     Y(:,i)
     Z(:,i)
1];
[w(:,i), ra(i)]=linprog(f,A,b,Aeq,beq,LB,UB);
end
ra=-ra;
proj_x=X'-w(n+1:n+m,:)';
proj_y=Y'+w(n+m+1:n+m+s,:)';
proj_z=Z'-w(n+m+s+1:n+m+s+q,:)';


end


